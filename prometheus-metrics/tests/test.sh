#!/bin/bash

mkdir -p /logs/verifier
echo 0 > /logs/verifier/reward.txt

pip3 install pytest==8.0.2 urllib3==1.26.18 --quiet --break-system-packages 2>/dev/null || pip3 install pytest==8.0.2 --quiet

python3 - << 'EOF'
import time, requests
deadline = time.time() + 120
while time.time() < deadline:
    try:
        if requests.get("http://localhost:9090/-/ready", timeout=2).status_code == 200:
            print("Prometheus ready.")
            break
    except Exception:
        pass
    time.sleep(2)
else:
    print("ERROR: Prometheus not ready in time.")
    exit(1)
EOF

pytest /tests/test_outputs.py -v --tb=short

if [ $? -eq 0 ]; then
    echo 1 > /logs/verifier/reward.txt
    echo "Task verification PASSED"
else
    echo "Task verification FAILED"
fi