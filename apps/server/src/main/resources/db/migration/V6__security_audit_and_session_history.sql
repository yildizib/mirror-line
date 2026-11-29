-- Identifiers are evidence, not live relationships. In particular failure writes in
-- REQUIRES_NEW must never wait for an enclosing transaction's FK row locks.
DO $$
DECLARE reference RECORD;
BEGIN
    FOR reference IN SELECT conname FROM pg_constraint
        WHERE conrelid = 'security_audit_events'::regclass AND contype = 'f'
    LOOP
        EXECUTE format('ALTER TABLE security_audit_events DROP CONSTRAINT %I', reference.conname);
    END LOOP;
END;
$$;

-- These unused, free-form metadata fields are deliberately not part of T7.
ALTER TABLE security_audit_events
    DROP COLUMN key_fingerprint,
    DROP COLUMN ip_prefix,
    DROP COLUMN platform,
    DROP COLUMN app_version;

ALTER TABLE security_audit_events ADD CONSTRAINT ck_audit_event_type CHECK (event_type IN (
    'ACCOUNT_REGISTERED', 'EMAIL_VERIFIED', 'LOGIN', 'LOGIN_ENROLLMENT',
    'PASSWORD_RESET_REQUEST', 'PASSWORD_RESET', 'AUTHENTICATION',
    'SESSION_CREATED', 'SESSION_ENDED', 'SESSION_REFRESHED', 'SESSION_LOGOUT', 'SESSION_REVOKED',
    'DEVICE_REGISTERED', 'DEVICE_REGISTRATION', 'DEVICE_REVOKED', 'DEVICE_ACTION',
    'PAIRING_CREATED', 'PAIRING_REDEEMED', 'PAIRING_PROOF_REJECTED', 'PAIRING_PROOF_ACCEPTED',
    'PAIRING_CONFIRMATION', 'PAIRING_COMPLETION', 'PAIRING_CANCELLED', 'PAIRING_EXPIRED', 'PAIRING_FAILURE',
    'KEY_ROTATION_STARTED', 'KEY_ROTATION_ACKNOWLEDGED', 'KEY_ROTATION_ACTIVATED',
    'KEY_ROTATION_REJECTED', 'KEY_ROTATION_RECOVERY_REQUIRED',
    'KEY_ROTATION_RECOVERY_CONFIRMED', 'KEY_ROTATION_OVERLAP_ENDED',
    'KEY_ROTATION_EMERGENCY',
    'RELAY_ACCEPTED', 'RELAY_REJECTED'
)) NOT VALID;
ALTER TABLE security_audit_events ADD CONSTRAINT ck_audit_failure_code CHECK (failure_code IS NULL OR failure_code IN (
    'VALIDATION_FAILED', 'AUTH_INVALID_CREDENTIALS', 'AUTH_FORBIDDEN', 'AUTH_SESSION_EXPIRED',
    'DEVICE_REVOKED', 'DEVICE_NOT_FOUND', 'DEVICE_LIMIT_REACHED', 'DEVICE_ROLE_CONFLICT',
    'PAIRING_STATE_INVALID', 'PAIRING_CODE_USED', 'PAIRING_CODE_INVALID', 'PAIRING_CODE_EXPIRED',
    'PAIRING_PROOF_INVALID', 'PAIRING_NOT_FOUND', 'SERVICE_UNAVAILABLE',
    'SIGN_OUT', 'USER_REVOKED', 'SECURITY_INVALIDATION', 'EXPIRED',
    'RELAY_POLICY_REJECTED', 'REPLAY_CONFLICT',
    'KEY_VERSION_INVALID', 'KEY_ROTATION_CONFLICT', 'KEY_ROTATION_NOT_DUE',
    'KEY_CONTINUITY_INVALID', 'KEY_ACK_NOT_REQUIRED', 'KEY_RECOVERY_REQUIRED',
    'KEY_ACK_INVALID', 'KEY_ROTATION_NOT_FOUND'
)) NOT VALID;

CREATE INDEX ix_audit_user_history ON security_audit_events (user_id, audit_event_id DESC);
CREATE INDEX ix_audit_retention ON security_audit_events (occurred_at);

CREATE FUNCTION security_audit_expires_at(created TIMESTAMPTZ)
RETURNS TIMESTAMPTZ LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT (created AT TIME ZONE 'UTC' + INTERVAL '1 year') AT TIME ZONE 'UTC';
$$;

CREATE OR REPLACE FUNCTION prevent_security_audit_mutation()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' AND
        security_audit_expires_at(OLD.occurred_at) <= statement_timestamp() THEN
        RETURN OLD;
    END IF;
    RAISE EXCEPTION 'security_audit_events are append-only until calendar-year expiry';
END;
$$;
CREATE TRIGGER trg_security_audit_no_truncate
BEFORE TRUNCATE ON security_audit_events
FOR EACH STATEMENT EXECUTE FUNCTION prevent_security_audit_mutation();

CREATE FUNCTION stamp_security_audit()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.occurred_at := clock_timestamp();
    RETURN NEW;
END;
$$;
CREATE TRIGGER trg_security_audit_timestamp BEFORE INSERT ON security_audit_events
FOR EACH ROW EXECUTE FUNCTION stamp_security_audit();

ALTER TABLE users ADD COLUMN last_login_device_id UUID;
ALTER TABLE sessions
    ADD COLUMN ended_at TIMESTAMPTZ,
    ADD COLUMN end_reason VARCHAR(32),
    ADD CONSTRAINT ck_session_end_reason CHECK (end_reason IS NULL OR end_reason IN (
        'SIGN_OUT', 'USER_REVOKED', 'SECURITY_INVALIDATION', 'DEVICE_REVOKED', 'EXPIRED'
    ));
UPDATE sessions SET ended_at = COALESCE(revoked_at, expires_at),
    end_reason = CASE WHEN status = 'EXPIRED' THEN 'EXPIRED' ELSE 'SECURITY_INVALIDATION' END
WHERE status <> 'ACTIVE';
UPDATE users u SET last_login_device_id = (
    SELECT s.device_id FROM sessions s WHERE s.user_id = u.user_id AND s.device_id IS NOT NULL
    ORDER BY s.issued_at DESC, s.session_id DESC LIMIT 1
) WHERE u.last_successful_login_at IS NOT NULL;
CREATE INDEX ix_sessions_user_history ON sessions (user_id, issued_at DESC, session_id DESC);
CREATE INDEX ix_sessions_active_expiry ON sessions (expires_at) WHERE status = 'ACTIVE';

-- Atomic with session creation/termination, including device and security actions.
CREATE FUNCTION record_session_lifecycle()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.device_id IS NOT NULL THEN
            NEW.issued_at := clock_timestamp();
            UPDATE users SET last_successful_login_at = NEW.issued_at, last_login_device_id = NEW.device_id
            WHERE user_id = NEW.user_id
              AND (last_successful_login_at IS NULL OR last_successful_login_at <= NEW.issued_at);
            INSERT INTO security_audit_events(event_type, result, user_id, device_id, session_id)
            VALUES ('SESSION_CREATED', 'SUCCESS', NEW.user_id, NEW.device_id, NEW.session_id);
        END IF;
    ELSIF OLD.status = 'ACTIVE' AND NEW.status <> 'ACTIVE' THEN
        NEW.ended_at := CASE WHEN NEW.status = 'EXPIRED' THEN NEW.expires_at ELSE clock_timestamp() END;
        NEW.end_reason := COALESCE(NEW.end_reason,
            CASE WHEN NEW.status = 'EXPIRED' THEN 'EXPIRED' ELSE 'SECURITY_INVALIDATION' END);
        INSERT INTO security_audit_events(event_type, result, user_id, device_id, session_id, failure_code)
        VALUES ('SESSION_ENDED', 'SUCCESS', NEW.user_id, NEW.device_id, NEW.session_id, NEW.end_reason);
    ELSIF OLD.status <> 'ACTIVE' AND NEW IS DISTINCT FROM OLD THEN
        RAISE EXCEPTION 'ended sessions are immutable';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER trg_session_lifecycle BEFORE INSERT OR UPDATE ON sessions
FOR EACH ROW EXECUTE FUNCTION record_session_lifecycle();
