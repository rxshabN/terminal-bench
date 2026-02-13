#!/bin/bash

mkdir -p /logs/verifier

service postgresql status || service postgresql start
pgrep mongod || mongod --fork --logpath /var/log/mongod.log

sleep 2

pip3 install asciinema pytest --quiet --break-system-packages 2>/dev/null || pip3 install asciinema pytest --quiet

pytest /tests/test_outputs.py -v --tb=short

if [ $? -eq 0 ]; then
  echo 1 > /logs/verifier/reward.txt
  echo "Migration verification PASSED"
else
  echo 0 > /logs/verifier/reward.txt
  echo "Migration verification FAILED"
fi