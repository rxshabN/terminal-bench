#!/bin/bash
while true; do
    for f in /var/log/transactions.log \
              /var/log/audit.log \
              /var/log/ledger-archive.log \
              /opt/metrics/daily-report.bin \
              /opt/metrics/perf-snapshot.bin; do
        if [ -f "$f" ]; then
            sleep 3
            rm -f "$f"
        fi
    done
    sleep 2
done