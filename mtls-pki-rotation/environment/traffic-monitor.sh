#!/bin/bash
sleep 3
while true; do
    CODE_ROOT=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/)
    if [ "$CODE_ROOT" != "200" ]; then
        echo "$(date) - DOWNTIME: / returned HTTP $CODE_ROOT" >> /tmp/downtime_recorded
    fi

    CODE_METRICS=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/metrics)
    if [ "$CODE_METRICS" != "200" ]; then
        echo "$(date) - DOWNTIME: /metrics returned HTTP $CODE_METRICS" >> /tmp/downtime_recorded
    fi

    sleep 0.1
done