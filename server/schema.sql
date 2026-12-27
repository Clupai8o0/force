CREATE TABLE IF NOT EXISTS codes (
    mail TEXT PRIMARY KEY,
    code TEXT,
    expires INTEGER NOT NULL,
    tries INTEGER NOT NULL,
    sent INTEGER NOT NULL,
    day INTEGER NOT NULL,
    count INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS codes_day ON codes(day);

CREATE TABLE IF NOT EXISTS sessions (
    token TEXT PRIMARY KEY,
    mail TEXT NOT NULL,
    terms INTEGER NOT NULL,
    day INTEGER NOT NULL,
    expires INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS sessions_mail ON sessions(mail);
CREATE INDEX IF NOT EXISTS sessions_expires ON sessions(expires);

CREATE TABLE IF NOT EXISTS asks (
    day INTEGER NOT NULL,
    mail TEXT NOT NULL,
    count INTEGER NOT NULL,
    PRIMARY KEY (day, mail)
);

CREATE TABLE IF NOT EXISTS paid (
    mail TEXT PRIMARY KEY,
    purchase TEXT,
    until INTEGER NOT NULL,
    month INTEGER NOT NULL,
    pack INTEGER NOT NULL,
    looked INTEGER NOT NULL,
    day INTEGER NOT NULL,
    today INTEGER NOT NULL,
    deleted INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS months (
    number TEXT PRIMARY KEY,
    mail TEXT NOT NULL,
    until INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS months_mail ON months(mail);

CREATE TABLE IF NOT EXISTS packs (
    number TEXT PRIMARY KEY
);
