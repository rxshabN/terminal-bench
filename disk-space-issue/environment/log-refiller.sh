#!/bin/bash

THRESHOLD=$((30 * 1024 * 1024))

while true; do
    sleep 8
    for log in /var/log/transactions.log /var/log/audit.log; do
        size=0
        if [ -f "$log" ]; then
            size=$(stat -c%s "$log" 2>/dev/null || echo 0)
        fi
        if [ "$size" -lt "$THRESHOLD" ]; then
            python3 -c "
import sys
with open('$log', 'ab') as f:
    f.write(b'R' * 50 * 1024 * 1024)
    f.flush()
" 2>/dev/null
        fi
    done
done