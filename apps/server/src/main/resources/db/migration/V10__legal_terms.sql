CREATE TABLE legal_terms_versions (
    version INTEGER PRIMARY KEY CHECK (version > 0),
    published BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE UNIQUE INDEX legal_terms_one_published ON legal_terms_versions (published) WHERE published;

CREATE TABLE legal_terms_translations (
    version INTEGER NOT NULL REFERENCES legal_terms_versions(version),
    locale VARCHAR(2) NOT NULL CHECK (locale IN ('en', 'tr')),
    title TEXT NOT NULL CHECK (title ~ '[^[:space:]]'),
    body TEXT NOT NULL CHECK (body ~ '[^[:space:]]'),
    PRIMARY KEY (version, locale)
);
