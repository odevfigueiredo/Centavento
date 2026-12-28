CREATE TABLE logins (code TEXT PRIMARY KEY, challenge TEXT NOT NULL, uid TEXT NOT NULL,
  email TEXT NOT NULL, until INTEGER NOT NULL, drive TEXT);
CREATE INDEX login_expiry ON logins(until);
CREATE INDEX login_owner ON logins(uid);
CREATE TABLE sessions (id TEXT PRIMARY KEY, uid TEXT NOT NULL, email TEXT NOT NULL,
  until INTEGER NOT NULL, drive TEXT);
CREATE INDEX session_expiry ON sessions(until);
CREATE INDEX session_owner ON sessions(uid);
CREATE TABLE receipts (id TEXT PRIMARY KEY, uid TEXT NOT NULL, kind TEXT NOT NULL,
  token TEXT NOT NULL, until INTEGER NOT NULL);
CREATE INDEX receipt_owner ON receipts(uid);
CREATE INDEX receipt_expiry ON receipts(until);
