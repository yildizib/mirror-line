ALTER TABLE pairing_challenge ADD COLUMN manual_code_hash VARCHAR(64) UNIQUE;

CREATE TABLE manual_pairing_attempts (
    account_id BIGINT PRIMARY KEY REFERENCES account(id) ON DELETE CASCADE,
    attempts INTEGER NOT NULL CHECK (attempts > 0),
    reset_at TIMESTAMPTZ NOT NULL
);
