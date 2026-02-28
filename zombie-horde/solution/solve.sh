#!/bin/bash
set -e

echo ""
for pattern in "config-guardian.sh" "config-patcher.sh" \
               "db-reinjector.sh" "runtime-config-sync.sh"; do
    for PID in $(pgrep -f "$pattern" 2>/dev/null || true); do
        echo "    kill -9 $PID  ($pattern)"
        kill -9 "$PID" 2>/dev/null || true
    done
done
sleep 1
echo "    Remaining:"
pgrep -af "guardian\|patcher\|reinjector\|sync" 2>/dev/null || echo "    None."

echo ""
python3 - << 'EOF'
import os
for cron in ('/etc/cron.d/overrides-restore', '/etc/cron.d/batch-runner'):
    if os.path.exists(cron):
        open(cron, 'w').write('# disabled\n')
        print(f"    {cron} disabled.")
    else:
        print(f"    {cron} not found.")
EOF


echo ""
python3 - << 'EOF'
path = "/opt/.config/tuning.conf"
required = {"reap_mode": "reap_mode=1",
            "worker_count": "worker_count=2",
            "log_level": "log_level=debug"}
lines = open(path).readlines()
out, found = [], set()
for line in lines:
    k = line.split("=")[0].strip()
    if k in required:
        out.append(required[k] + "\n"); found.add(k)
    else:
        out.append(line)
for k, v in required.items():
    if k not in found: out.append(v + "\n")
open(path, "w").writelines(out)
print("    tuning.conf:", open(path).read().strip())
EOF


echo ""
python3 - << 'EOF'
path = "/opt/.config/tuning.d/overrides.conf"
content = open(path).read().replace("override_reap_mode=0", "override_reap_mode=1")
open(path, "w").write(content)
print("    Updated:", open(path).read().strip())
EOF


echo ""
python3 - << 'EOF'
path = "/etc/supervisor/conf.d/supervisord.conf"
content = open(path).read()
content = content.replace(
    'PROCESSOR_CONFIG_PATH="/etc/processor/data-processor.conf"',
    'PROCESSOR_CONFIG_PATH="/opt/.config/tuning.conf"'
)
content = content.replace(
    'LOGGER_CONFIG="/etc/event-logger/wrong.conf"',
    'LOGGER_CONFIG="/etc/event-logger/main.conf"'
)
open(path, "w").write(content)
print("    Updated env vars:")
for line in open(path):
    if "CONFIG" in line and "environment" in line:
        print("   ", line.rstrip())
EOF


echo ""
python3 - << 'EOF'
content = """[daemon]
reap_enabled = yes
fork_interval_ms = 200
log_file = /var/log/event-logger.log
"""
open("/etc/event-logger/main.conf", "w").write(content)
print("    main.conf written.")
EOF

echo ""
python3 - << 'EOF'
import os
lock = "/run/event-logger/noreap.lock"
if os.path.exists(lock):
    os.remove(lock)
    print("    Lock file removed.")
else:
    print("    Already gone.")
EOF


echo ""
python3 - << 'EOF'
import sqlite3
conn = sqlite3.connect('/opt/.runtime/jobs.db')

print("    Current settings:", conn.execute("SELECT key, value FROM settings").fetchall())
triggers = conn.execute("SELECT name FROM sqlite_master WHERE type='trigger'").fetchall()
print("    Triggers before drop:", triggers)

conn.execute("DROP TRIGGER IF EXISTS enforce_reap_disabled")
conn.commit()

conn.execute("UPDATE settings SET value='enabled' WHERE key='reap_mode'")
conn.execute("UPDATE settings SET value='sigchld'  WHERE key='signal_mode'")
conn.commit()

print("    Updated settings:", conn.execute("SELECT key, value FROM settings").fetchall())
print("    Triggers remaining:", conn.execute(
      "SELECT name FROM sqlite_master WHERE type='trigger'").fetchall())
conn.close()
EOF


echo ""
supervisorctl restart data-processor
sleep 1
supervisorctl restart event-logger
sleep 1
supervisorctl restart batch-runner
sleep 3

echo ""
echo "    data-processor info:"
python3 -c "print(open('/var/run/data-processor.info').read().strip())"
echo "    event-logger info:"
python3 -c "print(open('/var/run/event-logger.info').read().strip())"
echo "    Restart counts:"
echo "      data-processor: $(cat /tmp/restart_count)"
echo "      event-logger:   $(cat /tmp/event_logger_restart_count)"


echo ""
sleep 5
for name in data-processor batch-runner event-logger; do
    COUNT=$(ps ax -o stat,cmd | grep '^Z' | grep -c "$name" || true)
    echo "    $name zombies: $COUNT"
done

echo ""
