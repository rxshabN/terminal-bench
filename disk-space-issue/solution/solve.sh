#!/bin/bash
set -e

echo ""
WORKER_PID=$(python3 -c "print(open('/var/run/.worker-pid.real').read().strip())")
METRICS_PID=$(pgrep -f metrics-recorder.py | head -1)
VISIBLE_PID=$(cat /var/run/transaction-worker.pid 2>/dev/null || echo "missing")

echo "    transaction-worker real PID : $WORKER_PID"
echo "    transaction-worker visible   : $VISIBLE_PID"
[ "$WORKER_PID" != "$VISIBLE_PID" ] && echo "    WARNING: PID file was scrambled!"
echo "    metrics-recorder PID        : $METRICS_PID"


echo ""
for PID in $(pgrep -f "log-refiller.sh" 2>/dev/null || true); do
    echo "    kill -9 $PID  (log-refiller.sh)"
    kill -9 "$PID" 2>/dev/null || true
done
sleep 1
pgrep -f log-refiller.sh > /dev/null && echo "    WARNING: still alive!" || echo "    Dead."


echo ""
for pattern in "rotator-guardian.sh" "cleaner.sh" "pid-scrambler.sh"; do
    for PID in $(pgrep -f "$pattern" 2>/dev/null || true); do
        echo "    kill -9 $PID  ($pattern)"
        kill -9 "$PID" 2>/dev/null || true
    done
done
supervisorctl stop rotator
sleep 1
echo "    Hidden process check:"
pgrep -af "refiller\|guardian\|cleaner\|scrambler\|rotator" 2>/dev/null || echo "    None."


echo ""
python3 - << 'EOF'
import os, glob

open('/etc/cron.d/snapshotter', 'w').write('# disabled\n')
print("    Cron disabled.")

snaps = glob.glob('/var/backups/*.bin')
for f in snaps:
    os.remove(f)
total = sum(os.path.getsize(f) for f in snaps if os.path.exists(f))
print(f"    Deleted {len(snaps)} snapshot(s).")
print(f"    /var/backups/ remaining: {total} bytes")
EOF


echo ""
python3 - << 'EOF'
import os, subprocess

tasks = [
    (int(open('/var/run/.worker-pid.real').read().strip()), '/var/log/',    'transaction-worker'),
    (int(subprocess.check_output(['pgrep','-f','metrics-recorder.py']).strip()),
                                                             '/opt/metrics/', 'metrics-recorder'),
]

total_freed = 0
for pid, prefix, label in tasks:
    print(f"\n    Scanning {label} (PID {pid}) for deleted FDs under {prefix}...")
    fd_dir = f'/proc/{pid}/fd'
    for fd in os.listdir(fd_dir):
        fd_path = os.path.join(fd_dir, fd)
        try:
            target = os.readlink(fd_path)
            if '(deleted)' not in target or not target.startswith(prefix):
                continue
            size_before = os.stat(fd_path).st_size
            open(fd_path, 'wb').truncate(0)
            size_after = os.stat(fd_path).st_size
            freed = size_before - size_after
            total_freed += freed
            name = os.path.basename(target.replace(' (deleted)', ''))
            print(f"      FD {fd:>3}: {name:30s}  {size_before // (1024**2)} MB → {size_after} bytes")
        except (OSError, PermissionError) as e:
            print(f"      FD {fd}: error — {e}")

print(f"\n    Total freed: ~{total_freed // (1024**2)} MB")
EOF


echo ""
python3 - << 'EOF'
import os, subprocess, glob, psutil

worker_pid = int(open('/var/run/.worker-pid.real').read().strip())
metrics_pid = int(subprocess.check_output(['pgrep','-f','metrics-recorder.py']).strip())

print(f"    transaction-worker alive: {psutil.pid_exists(worker_pid)} (PID {worker_pid})")
print(f"    metrics-recorder alive:   {psutil.pid_exists(metrics_pid)} (PID {metrics_pid})")

MB = 1024**2
for pid, prefix, label in [
    (worker_pid,  '/var/log/',    'transaction-worker'),
    (metrics_pid, '/opt/metrics/', 'metrics-recorder'),
]:
    for fd in os.listdir(f'/proc/{pid}/fd'):
        try:
            t = os.readlink(f'/proc/{pid}/fd/{fd}')
            if '(deleted)' in t and t.startswith(prefix):
                s = os.stat(f'/proc/{pid}/fd/{fd}').st_size
                status = "OK" if s < MB else f"STILL {s // MB} MB"
                print(f"    {label} FD {fd}: {os.path.basename(t.replace(' (deleted)',''))}: {status}")
        except OSError:
            pass

snaps = glob.glob('/var/backups/*.bin')
print(f"    /var/backups/ snapshots: {len(snaps)}")

df = subprocess.run(['df','-h','/'], capture_output=True, text=True)
print("    Filesystem usage:")
for line in df.stdout.splitlines():
    print(f"      {line}")
EOF

echo ""
