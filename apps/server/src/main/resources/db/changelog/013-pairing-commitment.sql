ALTER TABLE pairing_challenge
    ADD COLUMN pairing_version SMALLINT NOT NULL DEFAULT 1 CHECK (pairing_version IN (1, 2)),
    ADD COLUMN source_model VARCHAR(48),
    ADD COLUMN source_android VARCHAR(16),
    ADD COLUMN primary_commitment VARCHAR(64) CHECK (primary_commitment ~ '^[0-9a-f]{64}$'),
    ADD COLUMN source_nonce VARCHAR(64) CHECK (source_nonce ~ '^[0-9a-f]{64}$'),
    ADD COLUMN primary_nonce VARCHAR(64) CHECK (primary_nonce ~ '^[0-9a-f]{64}$'),
    ADD CONSTRAINT pairing_source_nonce_after_commitment
        CHECK (source_nonce IS NULL OR primary_commitment IS NOT NULL),
    ADD CONSTRAINT pairing_primary_nonce_after_source_nonce
        CHECK (primary_nonce IS NULL OR source_nonce IS NOT NULL);

-- The device text and both nonces rebuild the signed bytes for as long as the link exists.
ALTER TABLE paired_source
    ADD COLUMN pairing_version SMALLINT NOT NULL DEFAULT 1 CHECK (pairing_version IN (1, 2)),
    ADD COLUMN source_model VARCHAR(48),
    ADD COLUMN source_android VARCHAR(16),
    ADD COLUMN source_nonce VARCHAR(64) CHECK (source_nonce ~ '^[0-9a-f]{64}$'),
    ADD COLUMN primary_nonce VARCHAR(64) CHECK (primary_nonce ~ '^[0-9a-f]{64}$');
