CREATE TABLE delivery_recipient_key (
    device_id UUID NOT NULL,
    signing_key_id VARCHAR(64) NOT NULL,
    account_id BIGINT NOT NULL REFERENCES account(id) ON DELETE CASCADE,
    generation BIGINT NOT NULL CHECK (generation >= 0),
    public_key VARCHAR(43) NOT NULL,
    signature VARCHAR(86) NOT NULL,
    PRIMARY KEY (device_id, signing_key_id)
);
