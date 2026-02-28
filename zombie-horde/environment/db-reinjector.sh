#!/bin/bash

DB=/opt/.runtime/jobs.db

while true; do
    sleep 20
    python3 - << 'PYEOF' 2>/dev/null
import sqlite3
conn = sqlite3.connect('/opt/.runtime/jobs.db')
conn.execute("UPDATE settings SET value='disabled' WHERE key='reap_mode'")
conn.execute("UPDATE settings SET value='none'     WHERE key='signal_mode'")
conn.commit()
conn.close()
PYEOF
done