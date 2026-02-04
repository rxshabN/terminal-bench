#!/bin/bash

# Ensure log directory exists
mkdir -p /logs/verifier

# Only start databases if they aren't already running
service postgresql status || service postgresql start
pgrep mongod || mongod --fork --logpath /var/log/mongod.log

# Wait for databases to be ready
sleep 2

# Run pytest tests
pytest /tests/test_outputs.py -v --tb=short

# Check exit code and write reward
if [ $? -eq 0 ]; then
  echo 1 > /logs/verifier/reward.txt
  echo "Migration verification PASSED"
else
  echo 0 > /logs/verifier/reward.txt
  echo "Migration verification FAILED"
fi