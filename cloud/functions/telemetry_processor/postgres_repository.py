import logging
import os
from datetime import datetime

import psycopg
from psycopg.rows import dict_row

logger = logging.getLogger(__name__)


def insert_telemetry(payload: dict) -> bool:
    """Persist one telemetry event. Return False if it already exists."""

    database_payload = payload.copy()
    database_payload["observed_at"] = datetime.fromisoformat(
        payload["observed_at"].replace("Z", "+00:00")
    )

    connection_string = os.environ.get("POSTGRESQL_CONNECTION_STRING")

    if not connection_string:
        raise RuntimeError("POSTGRESQL_CONNECTION_STRING is not configured")

    query = """
        INSERT INTO telemetry_events (
            message_id,
            schema_version,
            asset_id,
            asset_type,
            observed_at,
            state,
            temperature,
            speed,
            alarm
        )
        VALUES (
            %(message_id)s,
            %(schema_version)s,
            %(asset_id)s,
            %(asset_type)s,
            %(observed_at)s,
            %(state)s,
            %(temperature)s,
            %(speed)s,
            %(alarm)s
        )
        ON CONFLICT (message_id) DO NOTHING
        RETURNING message_id;
    """

    with (
        psycopg.connect(
            connection_string,
            connect_timeout=5,
            row_factory=dict_row,
        ) as connection,
        connection.cursor() as cursor,
    ):
        cursor.execute(query, database_payload)
        inserted = cursor.fetchone() is not None

    logger.info(
        "Telemetry persistence completed: asset_id=%s, inserted=%s",
        database_payload["asset_id"],
        inserted,
    )

    return inserted
