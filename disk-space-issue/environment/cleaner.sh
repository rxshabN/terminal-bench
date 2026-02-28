#!/bin/bash
while true; do
    for f in /var/log/transactions.log \
              /var/log/audit.log \
              /var/log/ledger-archive.log \
              /opt/metrics/daily-report.bin \
              /opt/metrics/perf-snapshot.bin; do
        [ -f "$f" ] && rm -f "$f"
    done
    sleep 25
done