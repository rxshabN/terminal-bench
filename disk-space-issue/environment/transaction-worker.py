import time
import os

pid = os.getpid()

with open('/var/run/transaction-worker.pid', 'w') as f:
    f.write(str(pid))

with open('/var/run/.worker-pid.real', 'w') as f:
    f.write(str(pid))

os.makedirs('/var/log/worker-debug', exist_ok=True)
_noise_handles = []
for i in range(50):
    fh = open(f'/var/log/worker-debug/debug-{i:02d}.log', 'ab')
    fh.write(f"debug channel {i}\n".encode())
    fh.flush()
    _noise_handles.append(fh)

LOG_FILES = [
    '/var/log/transactions.log',
    '/var/log/audit.log',
    '/var/log/ledger-archive.log',
]

handles = []
for path in LOG_FILES:
    fh = open(path, 'ab')
    fh.write(f"INITIALIZING {path}...\n".encode())
    fh.write(b"D" * 55 * 1024 * 1024)
    fh.write(f"\n{path} READY.\n".encode())
    fh.flush()
    handles.append(fh)

count = 0
while True:
    handles[0].write(f"TXN_{count} PROCESSED OK\n".encode())
    handles[0].flush()
    handles[1].write(f"AUDIT_{count} VERIFIED\n".encode())
    handles[1].flush()
    handles[2].write(f"LEDGER_{count} BALANCED\n".encode())
    handles[2].flush()
    count += 1
    time.sleep(1)