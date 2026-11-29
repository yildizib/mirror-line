-- One durable, coalesced wake job per recipient. No token or product payload
-- is copied into the queue.
CREATE TABLE push_wake_jobs (
    recipient_user_id UUID NOT NULL,
    recipient_device_id UUID NOT NULL,
    generation BIGINT NOT NULL DEFAULT 1 CHECK (generation > 0),
    attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT statement_timestamp(),
    lease_id UUID,
    lease_until TIMESTAMPTZ,
    PRIMARY KEY (recipient_user_id, recipient_device_id),
    FOREIGN KEY (recipient_user_id, recipient_device_id)
        REFERENCES devices(user_id, device_id) ON DELETE CASCADE,
    CHECK ((lease_id IS NULL) = (lease_until IS NULL))
);

CREATE INDEX ix_push_wake_due ON push_wake_jobs(next_attempt_at);
CREATE INDEX ix_relay_expiry ON relay_envelopes(expires_at);
CREATE INDEX ix_pairing_create_idempotency_expiry ON pairing_create_idempotency(expires_at);
CREATE INDEX ix_pairing_session_expiry ON pairing_sessions(expires_at)
    WHERE state NOT IN ('COMPLETED','EXPIRED','CANCELLED','REJECTED','FAILED');

-- Retain only sender-scoped replay evidence after mailbox content expires.
CREATE TABLE relay_replay_tombstones (
    sender_user_id UUID NOT NULL,
    sender_device_id UUID NOT NULL,
    message_id UUID NOT NULL,
    envelope_digest BYTEA NOT NULL CHECK (octet_length(envelope_digest)=32),
    retained_until TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (sender_user_id,sender_device_id,message_id),
    FOREIGN KEY (sender_user_id,sender_device_id) REFERENCES devices(user_id,device_id)
);
CREATE INDEX ix_relay_replay_expiry ON relay_replay_tombstones(retained_until);

INSERT INTO relay_replay_tombstones
    (sender_user_id,sender_device_id,message_id,envelope_digest,retained_until)
SELECT sender_user_id,sender_device_id,message_id,envelope_digest,
    server_accepted_at + INTERVAL '192 hours'
FROM relay_envelopes
WHERE server_accepted_at + INTERVAL '192 hours' > statement_timestamp();

-- A deployment may already have pending messages accepted before V8.
INSERT INTO push_wake_jobs (recipient_user_id, recipient_device_id)
SELECT DISTINCT recipient_user_id, recipient_device_id
FROM relay_envelopes
WHERE status IN ('PENDING','DELIVERED') AND payload_purged_at IS NULL
    AND expires_at > statement_timestamp()
ON CONFLICT DO NOTHING;
