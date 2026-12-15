ALTER TABLE paired_source
    ADD COLUMN lifecycle_revision BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN lifecycle_actor VARCHAR(16),
    ADD COLUMN lifecycle_signature VARCHAR(88),
    ADD CHECK (lifecycle_revision >= 0),
    ADD CHECK ((lifecycle_revision = 0) = (lifecycle_signature IS NULL)),
    ADD CHECK ((lifecycle_actor IS NULL) = (lifecycle_signature IS NULL)),
    ADD CHECK (lifecycle_actor IN ('Primary', 'Source'));
