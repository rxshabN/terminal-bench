import time
import os

os.makedirs('/opt/metrics', exist_ok=True)

METRIC_FILES = [
    '/opt/metrics/daily-report.bin',
    '/opt/metrics/perf-snapshot.bin',
]

handles = []
for path in METRIC_FILES:
    fh = open(path, 'ab')
    fh.write(f"METRICS INIT {path}\n".encode())
    fh.write(b"M" * 60 * 1024 * 1024)
    fh.write(f"\n{path} INITIALIZED.\n".encode())
    fh.flush()
    handles.append(fh)

count = 0
while True:
    handles[0].write(f"METRIC_{count} recorded\n".encode())
    handles[0].flush()
    handles[1].write(f"PERF_{count} sampled\n".encode())
    handles[1].flush()
    count += 1
    time.sleep(2)