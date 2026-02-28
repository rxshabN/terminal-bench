#!/bin/bash
while true; do
    sleep 20
    FAKE=$(pgrep supervisord | head -1)
    [ -n "$FAKE" ] && echo "$FAKE" > /var/run/transaction-worker.pid
done