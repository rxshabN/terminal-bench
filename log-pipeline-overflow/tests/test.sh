#!/bin/bash

mkdir -p /logs/verifier
echo 0 > /logs/verifier/reward.txt

pip3 install pytest==8.0.2 urllib3==1.26.18 --quiet --break-system-packages 2>/dev/null || pip3 install pytest==8.0.2 --quiet

while ! python3 -c "import requests; r = requests.get('http://localhost:9200'); exit(0 if r.status_code == 200 else 1)" 2>/dev/null; do
    sleep 2
done

pytest /tests/test_outputs.py -v --tb=short

if [ $? -eq 0 ]; then
    echo 1 > /logs/verifier/reward.txt
    echo "Task verification PASSED"
else
    echo "Task verification FAILED"
fi