
CREATE TABLE IF NOT EXISTS telemetry_events (
    message_id UUID PRIMARY KEY,
    schema_version VARCHAR(10) NOT NULL,
    asset_id VARCHAR(50) NOT NULL,
    asset_type VARCHAR(50) NOT NULL,
    observed_at TIMESTAMPTZ NOT NULL,
    state VARCHAR(10) NOT NULL,
    temperature DOUBLE PRECISION NOT NULL,
    speed DOUBLE PRECISION NOT NULL,
    alarm BOOLEAN NOT NULL,
    received_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT chk_telemetry_state
        CHECK (state IN ('RUNNING', 'STOPPED')),

    CONSTRAINT chk_telemetry_temperature
        CHECK (temperature BETWEEN -50 AND 200),

    CONSTRAINT chk_telemetry_speed
        CHECK (speed >= 0)
);

CREATE INDEX IF NOT EXISTS idx_telemetry_asset_observed
    ON telemetry_events (asset_id, observed_at DESC);
