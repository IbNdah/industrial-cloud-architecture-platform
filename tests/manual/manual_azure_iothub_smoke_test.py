"""Publish exactly one fresh test telemetry message to Azure IoT Hub."""

import asyncio
from datetime import UTC, datetime
from pathlib import Path

from edge.industrial_gateway.config import GatewayConfig
from edge.industrial_gateway.mqtt_publisher import MqttPublisher
from edge.industrial_gateway.sqlite_buffer import SQLiteTelemetryBuffer
from edge.industrial_gateway.telemetry import TelemetrySnapshot


async def main() -> None:
    config = GatewayConfig.from_env()

    if config.transport != "azure_iot_hub":
        raise RuntimeError("GATEWAY_TRANSPORT must be azure_iot_hub")

    database_path = Path("data/azure_iothub_smoke_test.db")
    buffer = SQLiteTelemetryBuffer(database_path=database_path)
    publisher = None

    try:
        await buffer.initialize()

        # A dedicated database prevents unrelated telemetry from being published.
        existing_messages = await buffer.get_pending(limit=1)

        if existing_messages:
            raise RuntimeError(
                "Smoke test database contains pending messages. "
                "Inspect or clear the database before running the test."
            )

        snapshot = TelemetrySnapshot(
            schema_version="1.1",
            asset_id="M-101",
            asset_type="electric_motor",
            observed_at=datetime.now(UTC),
            state="RUNNING",
            temperature=42.5,
            speed=1450.0,
            alarm=False,
        )

        buffer_id = await buffer.add(snapshot)
        message_id = snapshot.message_id

        print(f"Test message stored in SQLite: {buffer_id}")
        print(f"Message ID: {message_id}")
        print(f"Target IoT Hub: {config.iot_hub_hostname}")

        publisher = MqttPublisher(buffer=buffer, config=config)
        publisher.connect()

        published_count = await publisher.publish_pending(limit=1)

        if published_count != 1:
            raise RuntimeError(f"Expected one published message, got {published_count}")

        pending_messages = await buffer.get_pending(limit=1)

        if pending_messages:
            raise RuntimeError("A message remains pending after publication.")

        print("RESULT: Azure IoT Hub MQTT publication successful")
        print("QoS 1 acknowledgement received.")
        print("SQLite message marked as SENT.")

    finally:
        if publisher is not None:
            publisher.disconnect()

        await buffer.close()


if __name__ == "__main__":
    asyncio.run(main())
