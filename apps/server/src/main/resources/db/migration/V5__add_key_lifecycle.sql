ALTER TABLE key_rotations
    ADD COLUMN activation_deadline TIMESTAMPTZ,
    ADD COLUMN overlap_ends_at TIMESTAMPTZ,
    ADD COLUMN proposal JSONB,
    ADD COLUMN proposal_digest BYTEA,
    ADD COLUMN old_signature BYTEA,
    ADD COLUMN new_signature BYTEA;

ALTER TABLE key_rotations
    ADD CONSTRAINT ck_rotation_proof CHECK (
        proposal IS NULL OR (
            activation_deadline IS NOT NULL
            AND proposal_digest IS NOT NULL AND old_signature IS NOT NULL
            AND new_signature IS NOT NULL
            AND
            activation_deadline = requested_at + INTERVAL '24 hours'
            AND octet_length(proposal_digest) = 32
            AND octet_length(old_signature) = 64
            AND octet_length(new_signature) = 64
            AND next_key_version = previous_key_version + 1
        )
    );

CREATE UNIQUE INDEX uq_key_rotation_pending
    ON key_rotations (user_id, device_id) WHERE state = 'PENDING';

CREATE TABLE key_rotation_required_peers (
    rotation_id UUID NOT NULL REFERENCES key_rotations(rotation_id),
    peer_user_id UUID NOT NULL,
    peer_device_id UUID NOT NULL,
    PRIMARY KEY (rotation_id, peer_user_id, peer_device_id),
    FOREIGN KEY (peer_user_id, peer_device_id)
        REFERENCES devices(user_id, device_id)
);

ALTER TABLE key_rotation_acks
    ADD COLUMN peer_key_version INTEGER,
    ADD COLUMN proof_signature BYTEA,
    ADD COLUMN trust_confirmed BOOLEAN NOT NULL DEFAULT FALSE,
    ADD CONSTRAINT ck_rotation_ack_proof CHECK (
        proof_signature IS NULL OR (
            peer_key_version > 0 AND octet_length(proof_signature) = 64
        )
    );

CREATE INDEX ix_key_rotation_deadline
    ON key_rotations(activation_deadline) WHERE state = 'PENDING';

ALTER TABLE key_rotations ADD UNIQUE (rotation_id, user_id);
ALTER TABLE key_rotations ADD UNIQUE (rotation_id, next_key_version);
ALTER TABLE key_rotation_required_peers
    ADD FOREIGN KEY (rotation_id, peer_user_id)
        REFERENCES key_rotations(rotation_id, user_id);
ALTER TABLE key_rotation_acks
    ADD FOREIGN KEY (rotation_id, acknowledged_key_version)
        REFERENCES key_rotations(rotation_id, next_key_version),
    ADD FOREIGN KEY (rotation_id, peer_user_id)
        REFERENCES key_rotations(rotation_id, user_id);

CREATE FUNCTION prevent_key_material_replacement()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF ROW(NEW.user_id, NEW.device_id, NEW.key_version,
           NEW.previous_key_version, NEW.signing_public_key,
           NEW.encryption_public_key, NEW.certificate_binding_material,
           NEW.key_fingerprint)
       IS DISTINCT FROM
       ROW(OLD.user_id, OLD.device_id, OLD.key_version,
           OLD.previous_key_version, OLD.signing_public_key,
           OLD.encryption_public_key, OLD.certificate_binding_material,
           OLD.key_fingerprint) THEN
        RAISE EXCEPTION 'registered key material is immutable; rotate to a new version';
    END IF;
    IF OLD.status IN ('RETIRED', 'REVOKED') AND NEW.status NOT IN ('RETIRED', 'REVOKED') THEN
        RAISE EXCEPTION 'retired or revoked key material cannot be reactivated';
    END IF;
    IF OLD.status = 'REVOKED' AND NEW.status <> 'REVOKED' THEN
        RAISE EXCEPTION 'revoked key material cannot be restored';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER trg_key_material_immutable BEFORE UPDATE ON device_key_versions
FOR EACH ROW EXECUTE FUNCTION prevent_key_material_replacement();

COMMENT ON COLUMN key_rotations.proposal IS
    'Strict public-key continuity transcript; no private material or session credentials.';
COMMENT ON TABLE key_rotation_required_peers IS
    'Snapshot of active paired peers at proposal time; revoked/unpaired peers are waived, never acknowledged.';
