import time
import os

pid = os.getpid()
with open('/var/run/fd-decoy.pid', 'w') as f:
    f.write(str(pid))

os.makedirs('/opt/metrics', exist_ok=True)

DECOY_FILES = [
    '/opt/metrics/daily-report.log',    
    '/opt/metrics/perf-snapshot.log',   
    '/tmp/transactions.log',
    '/tmp/audit.log',
]

handles = []
for path in DECOY_FILES:
    fh = open(path, 'wb')
    fh.write(b"Z" * 3 * 1024 * 1024)   
    fh.flush()
    handles.append(fh)

# Unlink all after opening
for path in DECOY_FILES:
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass

while True:
    for fh in handles:
        fh.write(b".")
        fh.flush()
    time.sleep(5)