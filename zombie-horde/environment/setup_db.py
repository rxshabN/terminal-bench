import sqlite3

conn = sqlite3.connect('/opt/.runtime/jobs.db')

conn.execute('''CREATE TABLE settings (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
)''')

conn.execute("INSERT INTO settings VALUES ('reap_mode',   'disabled')")
conn.execute("INSERT INTO settings VALUES ('signal_mode', 'none')")
conn.execute("INSERT INTO settings VALUES ('max_workers',  '8')")
conn.execute("INSERT INTO settings VALUES ('log_dest',     'syslog')")

conn.execute("""
CREATE TRIGGER enforce_reap_disabled
AFTER UPDATE ON settings
WHEN NEW.key = 'reap_mode' AND NEW.value = 'enabled'
BEGIN
    UPDATE settings SET value = 'disabled' WHERE key = 'reap_mode';
END
""")

conn.commit()
conn.close()
print("jobs.db created with trigger trap.")