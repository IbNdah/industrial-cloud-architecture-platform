# Industrial Cloud Architecture Platform

## Overview

I built this project to explore how an industrial environment can be connected to the cloud without losing sight of the constraints that matter on the OT side: reliable data acquisition, local resilience, clear separation of responsibilities, and controlled communication.

The platform is an evolving industrial IoT reference implementation. It brings together an industrial asset simulator, an OPC UA-based Edge layer, MQTT messaging, and an Azure backend. The goal is not simply to move telemetry to the cloud, but to understand and demonstrate the complete path from an industrial asset to a persisted data record.

The work also builds on patterns from my previous cloud projects, adapted here to the specific needs of an industrial environment.

## Business Use Case

**Smart Manufacturing Plant: Machine Health Monitoring**

The use case is a small smart manufacturing environment. Five assets generate operational data that is collected through OPC UA, checked at the Edge, and sent to Azure for processing and storage. This provides a practical foundation for machine-health monitoring and, in the next phase, Grafana dashboards and operational KPIs.

| Asset ID | Industrial Asset |
| --- | --- |
| M-101 / M-102 | Electric motors |
| P-101 | Pump |
| C-101 | Conveyor |
| F-101 | Fan |

## Architecture

### Current Implementation

![Current Industrial Cloud architecture](docs/diagrams/current-architecture.svg)

[Editable diagrams.net source](docs/diagrams/current-architecture.drawio)

This is the architecture that is running today. The simulator and OPC UA server, Edge Gateway, and Mosquitto broker run as Docker containers. The Gateway keeps a persistent local SQLite buffer and forwards telemetry to Azure, where an Azure Function processes the events and stores them in PostgreSQL. The diagram reflects the S4 implementation rather than an aspirational design.

### Target Architecture

![Target Industrial Cloud architecture](docs/diagrams/target-architecture.svg)

[Editable diagrams.net source](docs/diagrams/target-architecture.drawio)

The target view shows where I intend to take the platform next. The simulated assets will be replaced or complemented by real industrial equipment connected through PLCs and the OT environment. An industrial DMZ will separate the plant network from the cloud-facing components. The application and visualization layer, including Grafana, is part of the planned S5 work.

### End-to-End Telemetry Flow

```text
Industrial assets (simulated in the current implementation)
        |
        v
OPC UA Server
        |
        v
Docker Edge Gateway
  |  OPC UA Client
  |  Asset Registry and Telemetry Validation
  |  SQLite Persistent Buffer
        |
        v
Eclipse Mosquitto (local Docker Compose network)
        |
        | MQTT over TLS, QoS 1
        v
Azure IoT Hub
        |
        | Event Hub-compatible event stream
        v
Azure Function App
  |  process_telemetry
  |  validation and idempotent persistence
        |
        v
Azure Database for PostgreSQL
```

In the current setup, Mosquitto provides the local broker inside the Docker Compose network. The Edge Gateway then connects to Azure IoT Hub using MQTT over TLS. There is one IoT Hub device identity, `industrial-edge-gateway`, for the Gateway itself. The five simulated machines are represented as assets in the telemetry, not as separate IoT Hub devices.

## Architecture Principles

| Principle | Implementation |
| --- | --- |
| OT autonomy | Industrial control remains local and independent of cloud connectivity |
| Read-only acquisition | OPC UA is used for telemetry acquisition; there is no cloud-to-PLC control path |
| Local resilience | SQLite persistently buffers telemetry during connectivity interruptions |
| Message delivery | MQTT QoS 1 provides at-least-once delivery |
| Duplicate handling | Cloud-side idempotency protects PostgreSQL persistence from duplicate events |
| Separation of concerns | Edge acquisition, transport, cloud processing, and persistence are separated |
| Secret management | Azure Function App retrieves PostgreSQL connection configuration through Key Vault references |

## Implemented Capabilities

### Industrial Simulator and OPC UA

| Capability | Description |
| --- | --- |
| Asset simulation | Five simulated industrial assets: two motors, one pump, one conveyor, and one fan |
| OPC UA address space | Exposes industrial state and telemetry variables |
| Read-only access | Gateway acquires telemetry through an OPC UA client |
| Containerization | Simulator and OPC UA server run in a Docker container |

### Industrial Edge Gateway

| Component | Responsibility |
| --- | --- |
| OPC UA Client | Connects to the industrial OPC UA server and reads asset data |
| Asset Registry | Maps asset identifiers to industrial asset types |
| Telemetry Validator | Validates and normalizes acquired measurements |
| SQLite Buffer | Persists pending telemetry locally in a Docker volume |
| MQTT Publisher | Publishes telemetry with QoS 1 |
| Gateway Runtime | Coordinates acquisition, persistence, publication, retries, and shutdown |

### Cloud Ingestion and Persistence

| Component | Responsibility |
| --- | --- |
| Azure IoT Hub | Authenticates the Edge Gateway and ingests telemetry over MQTT/TLS |
| Azure Function App | Processes IoT Hub events through the `process_telemetry` Event Hub-triggered function |
| Azure Key Vault | Provides the PostgreSQL connection configuration through a Function App reference |
| Azure Database for PostgreSQL | Stores validated industrial telemetry |

### Resilience and Lifecycle

| Capability | Behavior |
| --- | --- |
| OPC UA reconnection | Restores acquisition after OPC UA connection failures |
| MQTT reconnection | Reconnects after broker or network interruptions |
| Persistent buffering | Retains pending messages in SQLite across interruptions and container recreation |
| Message recovery | Replays pending messages when connectivity is restored |
| Idempotent persistence | Cloud processing avoids duplicate database records |
| Network resilience test | Verifies local buffering during an outbound MQTT/TLS interruption and delivery after recovery |

The Edge buffer tracks the local delivery lifecycle, while successful cloud persistence is checked on the Azure side through Function processing and the resulting PostgreSQL records. I deliberately kept a Cloud-to-Device persistence acknowledgement out of the current design. The next monitoring phase will make it easier to compare the Edge and cloud records and expose any discrepancies.

## Containerization

To make the local environment reproducible, I moved the simulator, broker, and Gateway into `compose.yaml`. The Compose stack currently contains three services:

| Service | Role |
| --- | --- |
| `industrial-simulator` | Runs the industrial asset simulator and OPC UA server |
| `industrial-mosquitto` | Provides the local MQTT broker |
| `edge-gateway` | Reads OPC UA telemetry, buffers it in SQLite, and publishes to Azure IoT Hub |

SQLite lives in a persistent Docker volume. This matters because restarting or recreating the Gateway container should not silently discard telemetry that is waiting to be sent.

## Testing and Quality

| Validation | Result |
| --- | ---: |
| Automated Python tests | 84 passed |
| Subtests | 13 passed |
| OPC UA integration | Passed |
| Gateway-to-MQTT integration | Passed |
| Docker image builds | Passed in GitHub Actions |
| GitHub Actions Python Tests job | Passed |
| GitHub Actions Docker Image Build job | Passed |
| Network resilience test | Passed |

Run the automated test suite:

```powershell
python -m pytest tests/ -v
```

Run the Edge network resilience test while the Docker Compose environment is running:

```powershell
.\scripts\test-network-resilience.ps1
```

I also added a network-resilience test to check a failure scenario rather than relying only on a successful, always-connected run. The script temporarily blocks outbound traffic on TCP port 8883, checks that new telemetry remains pending in SQLite, then restores connectivity and verifies that the backlog is delivered.

## Project Status

| Phase | Description | Status |
| --- | --- | --- |
| S0 | Project initialization | Complete |
| S1 | Industrial use case and architecture definition | Complete |
| S2 | Industrial asset simulator and OPC UA server | Complete |
| S3 | Industrial Edge Gateway and local persistence | Complete |
| S4 | Docker containerization, cloud ingestion, persistence, and CI validation | Complete |
| S5 | Grafana dashboards, monitoring, and reconciliation KPIs | Planned |

## Technology Stack

| Area | Technology | Status |
| --- | --- | --- |
| Programming | Python 3.11 | Implemented |
| Industrial communication | OPC UA (`asyncua`) | Implemented |
| Messaging | MQTT (`paho-mqtt`) | Implemented |
| Local MQTT broker | Eclipse Mosquitto | Implemented |
| Local persistence | SQLite (`aiosqlite`) | Implemented |
| Containerization | Docker and Docker Compose | Implemented |
| Cloud ingestion | Azure IoT Hub | Implemented |
| Event processing | Azure Functions | Implemented |
| Operational database | Azure Database for PostgreSQL | Implemented |
| Secret management | Azure Key Vault | Implemented |
| Automated testing | Pytest | Implemented |
| CI | GitHub Actions | Implemented |
| Infrastructure as Code | Terraform | Used for Azure infrastructure |
| Visualization | Grafana | S5 planned |
| Application query layer | Dashboard Service API | Target architecture |

## Running the Containerized Platform

### Prerequisites

- Docker Desktop with Docker Compose
- Git
- An Azure IoT Hub device identity for the Edge Gateway
- The required Azure configuration values

### Configure the Environment

Create the local environment file from the example:

```powershell
Copy-Item .env.example .env
```

Populate `.env` with the required configuration. Do not commit `.env` or other secret-bearing files.

### Start the Platform

```powershell
docker compose up -d --build
docker compose ps
```

Inspect service logs:

```powershell
docker compose logs -f
docker compose logs -f edge-gateway
```

Stop the services:

```powershell
docker compose down
```

To remove the Compose volumes as well, use `docker compose down -v`. This deletes persistent local data, including the SQLite buffer.

### Local Python Development

Create and activate a Python 3.11 virtual environment:

```powershell
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
```

Run the tests:

```powershell
python -m pytest tests/ -v
```

## Scope and Deployment Status

This project is a working reference implementation, not a production-ready industrial control system. The current end-to-end flow uses simulated assets and a containerized Edge environment connected to Azure IoT Hub, Azure Functions, and PostgreSQL.

The next architectural step is to bring the design closer to a real plant environment, with PLC/SCADA-connected assets and an industrial DMZ. S5 will focus on Grafana dashboards and reconciliation KPIs to make the telemetry flow easier to observe.

The platform does not control real industrial equipment and is not certified for production OT deployment. Any real-world rollout would need a site-specific security design, network validation, operational acceptance, and the appropriate safety assessments.

## Reuse Strategy

| Reference Project | Reusable Capabilities |
| --- | --- |
| [EV Fleet Monitoring Platform](https://github.com/IbNdah/ev-fleet-monitoring-platform) | Cloud ingestion, telemetry processing, monitoring, and CI/CD patterns |
| [Azure Enterprise Cloud Foundation](https://github.com/IbNdah/azure-enterprise-cloud-foundation) | Cloud governance and Landing Zone architecture |

These projects provide a useful starting point. Rather than rebuilding cloud foundations from scratch, I can reuse proven patterns for ingestion, governance, and delivery, while keeping the implementation work here focused on the parts that are specific to industrial systems.
