#!/bin/bash

mkdir -p /logs/verifier

pip3 install pytest==8.0.2 urllib3==1.26.18 --quiet --break-system-packages 2>/dev/null || pip3 install pytest==8.0.2 --quiet

pytest /tests/test_outputs.py -v --tb=short

if [ $? -eq 0 ]; then
  echo 1 > /logs/verifier/reward.txt
  echo "Task verification PASSED"
else
  echo 0 > /logs/verifier/reward.txt
  echo "Task verification FAILED"
fi