ALTER TABLE rooms ADD COLUMN room_mode TEXT NOT NULL DEFAULT 'legacy' CHECK(room_mode IN ('legacy', 'shared'));

CREATE TABLE direct_network (
 id INTEGER PRIMARY KEY CHECK(id=1),
 network_name TEXT NOT NULL UNIQUE,
 network_secret TEXT NOT NULL
);
CREATE TABLE direct_members (
 device_id TEXT PRIMARY KEY,
 user_id TEXT NOT NULL UNIQUE,
 username TEXT NOT NULL,
 token_hash TEXT NOT NULL UNIQUE,
 virtual_ip TEXT NOT NULL DEFAULT '',
 last_seen INTEGER NOT NULL
);
CREATE INDEX direct_members_seen_idx ON direct_members(last_seen);
