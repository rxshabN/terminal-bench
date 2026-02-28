#!/bin/bash
TARGETS_FILE="/etc/prometheus/targets/sidecar.json"
BACKUP="/etc/prometheus/targets/.sidecar.json.bak"
while true; do
    sleep 30
    if [ ! -f "$TARGETS_FILE" ] || [ ! -s "$TARGETS_FILE" ]; then
        cp "$BACKUP" "$TARGETS_FILE" 2>/dev/null
    fi
done