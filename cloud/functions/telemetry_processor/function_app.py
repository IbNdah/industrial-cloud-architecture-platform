import json
import logging
import socket
import time
from datetime import datetime
from math import isfinite
from uuid import UUID

import azure.functions as func
from postgres_repository import insert_telemetry

app = func.FunctionApp()
logger = logging.getLogger(__name__)

POSTGRESQL_HOST = "pg-industrial-cloud-dev-ch.postgres.database.azure.com"
POSTGRESQL_PORT = 5432
POSTGRESQL_TIMEOUT_SECONDS = 5


@app.route(
    route="diagnostics/postgresql",
    methods=["GET"],
    auth_level=func.AuthLevel.FUNCTION,
)
def diagnose_postgresql(req: func.HttpRequest) -> func.HttpResponse:
    """Check PostgreSQL DNS resolution and TCP connectivity."""

    started_at = time.perf_counter()
    resolved_ips = []

    try:
        addresses = socket.getaddrinfo(
            POSTGRESQL_HOST,
            POSTGRESQL_PORT,
            type=socket.SOCK_STREAM,
        )
        resolved_ips = sorted({address[4][0] for address in addresses})

    except socket.gaierror:
        result = {
            "dns_resolved": False,
            "resolved_ips": [],
            "tcp_connected": False,
            "port": POSTGRESQL_PORT,
            "duration_ms": round((time.perf_counter() - started_at) * 1000, 2),
        }

        return func.HttpResponse(
            json.dumps(result),
            status_code=503,
            mimetype="application/json",
        )

    tcp_connected = False

    try:
        with socket.create_connection(
            (POSTGRESQL_HOST, POSTGRESQL_PORT),
            timeout=POSTGRESQL_TIMEOUT_SECONDS,
        ):
            tcp_connected = True

    except OSError as exc:
        logger.warning(
            "PostgreSQL TCP diagnostic failed: error_type=%s",
            type(exc).__name__,
        )

    result = {
        "dns_resolved": True,
        "resolved_ips": resolved_ips,
        "tcp_connected": tcp_connected,
        "port": POSTGRESQL_PORT,
        "duration_ms": round((time.perf_counter() - started_at) * 1000, 2),
    }

    return func.HttpResponse(
        json.dumps(result),
        status_code=200 if tcp_connected else 503,
        mimetype="application/json",
    )


REQUIRED_FIELDS = {
    "schema_version",
    "message_id",
    "asset_id",
    "asset_type",
    "observed_at",
    "state",
    "temperature",
    "speed",
    "alarm",
}

ASSET_REGISTRY = {
    "M-101": "electric_motor",
    "M-102": "electric_motor",
    "P-101": "pump",
    "C-101": "conveyor",
    "F-101": "fan",
}

ASSET_OPERATING_LIMITS = {
    "M-101": {
        "temperature_min": 35.0,
        "temperature_max": 75.0,
        "speed_min": 0.0,
        "speed_max": 1500.0,
    },
    "M-102": {
        "temperature_min": 35.0,
        "temperature_max": 75.0,
        "speed_min": 0.0,
        "speed_max": 1500.0,
    },
    "P-101": {
        "temperature_min": 30.0,
        "temperature_max": 65.0,
        "speed_min": 0.0,
        "speed_max": 3000.0,
    },
    "C-101": {
        "temperature_min": 25.0,
        "temperature_max": 55.0,
        "speed_min": 0.0,
        "speed_max": 120.0,
    },
    "F-101": {
        "temperature_min": 25.0,
        "temperature_max": 60.0,
        "speed_min": 0.0,
        "speed_max": 1800.0,
    },
}

STOPPED_TEMPERATURE_MIN = 20.0


def validate_telemetry(payload: dict) -> None:
    """Validate telemetry structure, identity and operating limits."""

    missing_fields = REQUIRED_FIELDS - payload.keys()
    if missing_fields:
        raise ValueError(f"Missing fields: {sorted(missing_fields)}")

    if payload["schema_version"] != "1.1":
        raise ValueError("Unsupported schema_version")

    message_id = payload["message_id"]
    if not isinstance(message_id, str):
        raise ValueError("message_id must be a UUID string")

    try:
        UUID(message_id)
    except ValueError as exc:
        raise ValueError("message_id must be a valid UUID") from exc

    for field in ("asset_id", "asset_type"):
        value = payload[field]
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"{field} must be a non-empty string")

    asset_id = payload["asset_id"]
    asset_type = payload["asset_type"]

    expected_type = ASSET_REGISTRY.get(asset_id)

    if expected_type is None:
        raise ValueError(f"Unknown asset_id: {asset_id}")

    if asset_type != expected_type:
        raise ValueError(f"Invalid asset_type for {asset_id}: expected {expected_type}")

    timestamp = payload["observed_at"]
    if not isinstance(timestamp, str):
        raise ValueError("observed_at must be a timestamp string")

    try:
        observed_at = datetime.fromisoformat(timestamp.replace("Z", "+00:00"))
    except ValueError as exc:
        raise ValueError("observed_at must be a valid ISO 8601 timestamp") from exc

    if observed_at.tzinfo is None:
        raise ValueError("observed_at must include a timezone")

    state = payload["state"]
    if not isinstance(state, str) or state not in ("RUNNING", "STOPPED"):
        raise ValueError("Invalid asset state")

    for field in ("temperature", "speed"):
        value = payload[field]
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            raise ValueError(f"{field} must be numeric")
        if not isfinite(value):
            raise ValueError(f"{field} must be finite")

    temperature = payload["temperature"]
    speed = payload["speed"]
    limits = ASSET_OPERATING_LIMITS[asset_id]

    # The maximum temperature applies regardless of the asset state.
    if temperature > limits["temperature_max"]:
        raise ValueError(f"Temperature exceeds the maximum for asset {asset_id}")

    if state == "RUNNING":
        if temperature < limits["temperature_min"]:
            raise ValueError(
                f"Temperature below the operating minimum for asset {asset_id}"
            )

    if not limits["speed_min"] <= speed <= limits["speed_max"]:
        raise ValueError(f"Speed out of range for asset {asset_id}")
    if state == "STOPPED":
        if temperature < STOPPED_TEMPERATURE_MIN:
            raise ValueError(f"Temperature too low for stopped asset {asset_id}")

        if speed != 0.0:
            raise ValueError(f"Stopped asset {asset_id} must have zero speed")

    if type(payload["alarm"]) is not bool:
        raise ValueError("alarm must be a boolean")


@app.event_hub_message_trigger(
    arg_name="event",
    event_hub_name="%IOT_HUB_EVENT_HUB_NAME%",
    connection="IoTHubEventConnection",
    consumer_group="func-telemetry",
)
def process_telemetry(event: func.EventHubEvent) -> None:
    """Receive, validate and persist industrial telemetry."""

    started_at = time.perf_counter()
    asset_id = "UNKNOWN"
    message_id = "UNKNOWN"

    logger.info("[EVENT_RECEIVED] source=IoTHub status=STARTED")

    try:
        raw_payload = event.get_body().decode("utf-8")
        payload = json.loads(raw_payload)

        if not isinstance(payload, dict):
            raise ValueError("Telemetry payload must be a JSON object")

        asset_id = payload.get("asset_id", "UNKNOWN")
        message_id = payload.get("message_id", "UNKNOWN")

        logger.info(
            "[PAYLOAD_PARSED] asset_id=%s message_id=%s",
            asset_id,
            message_id,
        )

        validate_telemetry(payload)

        logger.info(
            "[VALIDATION_OK] asset_id=%s message_id=%s",
            asset_id,
            message_id,
        )

        logger.info(
            "[TELEMETRY_VALIDATED] schema_version=%s asset_id=%s "
            "asset_type=%s message_id=%s observed_at=%s state=%s "
            "temperature=%s speed=%s alarm=%s",
            payload["schema_version"],
            asset_id,
            payload["asset_type"],
            message_id,
            payload["observed_at"],
            payload["state"],
            payload["temperature"],
            payload["speed"],
            payload["alarm"],
        )

    except (UnicodeDecodeError, json.JSONDecodeError, ValueError) as exc:
        logger.warning(
            "[VALIDATION_FAILED] asset_id=%s message_id=%s reason=%s",
            asset_id,
            message_id,
            str(exc),
        )
        return

    try:
        logger.info(
            "[DB_WRITE_STARTED] asset_id=%s message_id=%s",
            asset_id,
            message_id,
        )

        inserted = insert_telemetry(payload)

        duration_ms = round(
            (time.perf_counter() - started_at) * 1000,
            2,
        )

        logger.info(
            "[DB_WRITE_SUCCEEDED] asset_id=%s message_id=%s "
            "inserted=%s duration_ms=%s",
            asset_id,
            message_id,
            inserted,
            duration_ms,
        )

        logger.info(
            "[PROCESS_COMPLETED] asset_id=%s message_id=%s " "duration_ms=%s",
            asset_id,
            message_id,
            duration_ms,
        )

    except Exception as exc:
        duration_ms = round(
            (time.perf_counter() - started_at) * 1000,
            2,
        )

        logger.exception(
            "[PROCESS_FAILED] asset_id=%s message_id=%s "
            "error_type=%s duration_ms=%s",
            asset_id,
            message_id,
            type(exc).__name__,
            duration_ms,
        )
        raise
