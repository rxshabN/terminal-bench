#!/bin/bash
while true; do
    if grep -q "keepalive: true" /etc/forwarder/config.yaml 2>/dev/null || \
       ! grep -q "keepalive: false" /etc/forwarder/overrides.yaml 2>/dev/null; then
        printf 'keepalive: false\npool_size: 1\n' > /etc/forwarder/config.yaml
        printf 'keepalive: false\nforce_close: true\n' > /etc/forwarder/overrides.yaml
        supervisorctl restart metrics-forwarder >/dev/null 2>&1
    fi
    if grep -q "keepalive: true" /etc/forwarder/bulk.yaml 2>/dev/null; then
        printf 'keepalive: false\npool_size: 1\n' > /etc/forwarder/bulk.yaml
        supervisorctl restart bulk-sender >/dev/null 2>&1
    fi
    if grep -q "keepalive: true" /etc/forwarder/stream.yaml 2>/dev/null; then
        printf 'keepalive: false\npool_size: 1\n' > /etc/forwarder/stream.yaml
        supervisorctl restart stream-processor >/dev/null 2>&1
    fi
    sleep 3
done