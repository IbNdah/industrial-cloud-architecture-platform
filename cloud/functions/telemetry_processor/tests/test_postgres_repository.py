from datetime import UTC, datetime
from unittest.mock import MagicMock

import postgres_repository
import pytest


@pytest.fixture
def database_mocks(monkeypatch):
    connection = MagicMock()
    cursor = MagicMock()

    connection.__enter__.return_value = connection
    connection.cursor.return_value.__enter__.return_value = cursor

    monkeypatch.setenv(
        "POSTGRESQL_CONNECTION_STRING",
        "postgresql://test:test@localhost:5432/testdb",
    )

    monkeypatch.setattr(
        postgres_repository.psycopg,
        "connect",
        MagicMock(return_value=connection),
    )

    return connection, cursor


@pytest.fixture
def telemetry_payload():
    return {
        "message_id": "d9428888-122b-4b6a-9c2a-3f2a4c7d8e10",
        "schema_version": "1.1",
        "asset_id": "M-101",
        "asset_type": "electric_motor",
        "observed_at": "2026-12-13T18:00:00Z",
        "state": "RUNNING",
        "temperature": 42.5,
        "speed": 1450.0,
        "alarm": False,
    }


def test_insert_telemetry_success(database_mocks, telemetry_payload):
    _, cursor = database_mocks
    cursor.fetchone.return_value = {"message_id": telemetry_payload["message_id"]}

    result = postgres_repository.insert_telemetry(telemetry_payload)

    assert result is True
    cursor.execute.assert_called_once()

    query_parameters = cursor.execute.call_args.args[1]
    observed_at = query_parameters["observed_at"]

    assert isinstance(observed_at, datetime)
    assert observed_at.tzinfo is not None
    assert observed_at.utcoffset() == UTC.utcoffset(observed_at)


def test_insert_telemetry_duplicate(database_mocks, telemetry_payload):
    _, cursor = database_mocks
    cursor.fetchone.return_value = None

    result = postgres_repository.insert_telemetry(telemetry_payload)

    assert result is False
    cursor.execute.assert_called_once()


def test_insert_telemetry_missing_connection_string(
    monkeypatch,
    telemetry_payload,
):
    monkeypatch.delenv("POSTGRESQL_CONNECTION_STRING", raising=False)

    with pytest.raises(RuntimeError, match="POSTGRESQL_CONNECTION_STRING"):
        postgres_repository.insert_telemetry(telemetry_payload)


def test_insert_telemetry_database_error(database_mocks, telemetry_payload):
    connection, _ = database_mocks
    connection.__enter__.side_effect = Exception("Database unavailable")

    with pytest.raises(Exception, match="Database unavailable"):
        postgres_repository.insert_telemetry(telemetry_payload)
