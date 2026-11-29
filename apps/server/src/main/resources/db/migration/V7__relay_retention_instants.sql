-- Mailbox retention is elapsed time, independent of the database session timezone.
CREATE FUNCTION relay_expires_at(accepted_at TIMESTAMPTZ)
RETURNS TIMESTAMPTZ LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT accepted_at + INTERVAL '168 hours';
$$;

CREATE OR REPLACE FUNCTION enforce_relay_envelope_ttl()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        NEW.server_accepted_at := clock_timestamp();
        NEW.expires_at := relay_expires_at(NEW.server_accepted_at);
    ELSIF NEW.server_accepted_at IS DISTINCT FROM OLD.server_accepted_at
        OR NEW.expires_at IS DISTINCT FROM OLD.expires_at THEN
        RAISE EXCEPTION 'relay acceptance and expiry times are server-controlled';
    END IF;
    RETURN NEW;
END;
$$;

-- Correct legacy rows that have an overly long lifetime without extending
-- the lifetime of any already accepted envelope.
ALTER TABLE relay_envelopes DISABLE TRIGGER trg_relay_envelopes_enforce_ttl;
UPDATE relay_envelopes SET expires_at = relay_expires_at(server_accepted_at)
    WHERE expires_at > relay_expires_at(server_accepted_at);
ALTER TABLE relay_envelopes ENABLE TRIGGER trg_relay_envelopes_enforce_ttl;

-- A monotonic position prevents wall-clock corrections from changing mailbox order.
ALTER TABLE relay_envelopes ADD COLUMN mailbox_sequence BIGINT GENERATED ALWAYS AS IDENTITY;
ALTER TABLE relay_envelopes ADD UNIQUE (mailbox_sequence);
CREATE INDEX ix_relay_recipient_sequence
    ON relay_envelopes (recipient_user_id, recipient_device_id, mailbox_sequence)
    WHERE status IN ('PENDING', 'DELIVERED') AND payload_purged_at IS NULL;
