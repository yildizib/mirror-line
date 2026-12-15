CREATE TABLE delivery_queue (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    challenge_id UUID NOT NULL REFERENCES pairing_challenge(public_id) ON DELETE CASCADE,
    message_id UUID NOT NULL,
    generation BIGINT NOT NULL,
    recipient_key_id VARCHAR(64) NOT NULL,
    consent_revision BIGINT NOT NULL,
    lifecycle_revision BIGINT NOT NULL,
    permission VARCHAR(40) NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    envelope TEXT NOT NULL,
    UNIQUE (challenge_id, message_id)
);

CREATE INDEX delivery_queue_fetch ON delivery_queue(challenge_id, id);
CREATE INDEX delivery_queue_expiry ON delivery_queue(expires_at);
