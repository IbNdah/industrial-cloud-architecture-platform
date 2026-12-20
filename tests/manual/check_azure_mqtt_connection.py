import asyncio

from edge.industrial_gateway.config import GatewayConfig
from edge.industrial_gateway.mqtt_publisher import MqttPublisher
from edge.industrial_gateway.sqlite_buffer import SQLiteTelemetryBuffer


async def main():
    config = GatewayConfig.from_env()

    buffer = SQLiteTelemetryBuffer("data/azure_iothub_smoke_test.db")
    await buffer.initialize()

    publisher = MqttPublisher(
        buffer=buffer,
        config=config,
    )

    try:
        publisher.connect()
        print("SUCCESS: Azure MQTT connection established.")

    except Exception as exc:
        print(f"CONNECTION FAILED: {type(exc).__name__}: {exc}")

    finally:
        publisher.disconnect()
        await buffer.close()


if __name__ == "__main__":
    asyncio.run(main())
