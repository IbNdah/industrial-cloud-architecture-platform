"""Republish one previously persisted telemetry message to test idempotency."""

import asyncio
from datetime import datetime
from pathlib import Path
from uuid import uuid4

from edge.industrial_gateway.config import GatewayConfig
from edge.industrial_gateway.mqtt_publisher import MqttPublisher
from edge.industrial_gateway.sqlite_buffer import SQLiteTelemetryBuffer
from edge.industrial_gateway.telemetry import TelemetrySnapshot


MESSAGE_ID = "948a1bd7-8a17-4436-9323-0aae39fc7772"

PAYLOAD = {
    "schema_version": "1.1",
    "message_id": MESSAGE_ID,
    "asset_id": "C-101",
    "asset_type": "conveyor",
    "observed_at": "2026-12-20T15:05:09.704175Z",
    "state": "RUNNING",
    "temperature": 43.3,
    "speed": 74.62,
    "alarm": False,
}


async def main() -> None:
    config = GatewayConfig.from_env()

    if config.transport != "azure_iot_hub":
        raise RuntimeError("GATEWAY_TRANSPORT must be azure_iot_hub")

    # A fresh isolated database avoids touching the operational Edge buffer.
    database_path = Path("data") / f"idempotency_replay_{uuid4().hex}.db"
    buffer = SQLiteTelemetryBuffer(database_path=database_path)
    publisher = None

    snapshot = TelemetrySnapshot(
        schema_version=PAYLOAD["schema_version"],
        message_id=PAYLOAD["message_id"],
        asset_id=PAYLOAD["asset_id"],
        asset_type=PAYLOAD["asset_type"],
        observed_at=datetime.fromisoformat(
            PAYLOAD["observed_at"].replace("Z", "+00:00")
        ),
        state=PAYLOAD["state"],
        temperature=PAYLOAD["temperature"],
        speed=PAYLOAD["speed"],
        alarm=PAYLOAD["alarm"],
    )

    try:
        await buffer.initialize()
        buffer_id = await buffer.add(snapshot)

        print("Idempotency replay prepared.")
        print(f"Asset: {PAYLOAD['asset_id']}")
        print(f"Message ID: {MESSAGE_ID}")
        print(f"IoT Hub: {config.iot_hub_hostname}")
        print(f"Isolated SQLite database: {database_path}")
        print("Publishing exactly one message...")

        publisher = MqttPublisher(buffer=buffer, config=config)
        publisher.connect()

        published_count = await publisher.publish_pending(limit=1)

        if published_count != 1:
            raise RuntimeError(
                f"Expected exactly one published message, got {published_count}"
            )

        pending = await buffer.get_pending(limit=1)
        if pending:
            raise RuntimeError("Message remains pending after MQTT publication")

        print("RESULT: MQTT publication acknowledged (QoS 1).")
        print(f"Local buffer record: {buffer_id}")
        print("Check Application Insights for inserted=False.")
        print(f"Expected message_id: {MESSAGE_ID}")

    finally:
        if publisher is not None:
            publisher.disconnect()
        await buffer.close()


if __name__ == "__main__":
    asyncio.run(main())
