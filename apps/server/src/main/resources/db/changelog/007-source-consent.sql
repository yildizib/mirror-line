ALTER TABLE paired_source
    ADD COLUMN link_status VARCHAR(16) NOT NULL DEFAULT 'Active',
    ADD COLUMN consent_revision BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN consent_permissions VARCHAR(255) NOT NULL DEFAULT '',
    ADD COLUMN consent_signature VARCHAR(88),
    ADD CHECK (link_status IN ('Active', 'Suspended', 'Removed')),
    ADD CHECK (consent_revision >= 0),
    ADD CHECK ((consent_revision = 0) = (consent_signature IS NULL));
