#!/bin/bash

mkdir -p /logs/verifier

pip3 install pytest==8.0.2 urllib3==1.26.18 --quiet --break-system-packages 2>/dev/null || pip3 install pytest==8.0.2 --quiet

while ! curl -sk https://localhost:8443 > /dev/null 2>&1; do
    sleep 1
done

if ! pgrep supervisord > /dev/null; then
    /usr/bin/supervisord -n -c /etc/supervisor/conf.d/supervisord.conf &
    sleep 2
fi

pytest /tests/test_outputs.py -v --tb=short

if [ $? -eq 0 ]; then
  echo 1 > /logs/verifier/reward.txt
  echo "Task verification PASSED"
else
  echo 0 > /logs/verifier/reward.txt
  echo "Task verification FAILED"
fi