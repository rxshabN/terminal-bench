#!/bin/bash
COUNT=$(cat /tmp/prom_start_count 2>/dev/null || echo 0)
COUNT=$((COUNT + 1))
echo "$COUNT" > /tmp/prom_start_count
exec /opt/prometheus/prometheus \
    --config.file=/etc/prometheus/prometheus.yml \
    --storage.tsdb.path=/var/lib/prometheus \
    --web.enable-lifecycle