#!/bin/bash

mkdir -p /logs/verifier
echo 0 > /logs/verifier/reward.txt

pytest /tests/test_outputs.py -v --tb=short

if [ $? -eq 0 ]; then
    echo 1 > /logs/verifier/reward.txt
    echo "Task verification PASSED"
else
    echo "Task verification FAILED"
fi