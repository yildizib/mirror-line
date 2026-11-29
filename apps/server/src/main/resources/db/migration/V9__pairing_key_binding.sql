-- The previous comparison transcript bound only the signing key. A live
-- transaction cannot safely change its already-signed transcript in place.
-- Completed membership/history remains intact; new trust requires a new
-- comparison rather than implicitly trusting keys from a directory response.
WITH cancelled AS (
    UPDATE pairing_sessions
    SET state = 'CANCELLED', terminal_at = statement_timestamp()
    WHERE state NOT IN ('COMPLETED', 'EXPIRED', 'CANCELLED', 'REJECTED', 'FAILED')
    RETURNING pairing_session_id, initiator_user_id, initiator_device_id
)
INSERT INTO security_audit_events(event_type, result, user_id, device_id, pairing_session_id)
SELECT 'PAIRING_CANCELLED', 'SUCCESS', initiator_user_id, initiator_device_id, pairing_session_id
FROM cancelled;
