#!/bin/bash

CONF=/etc/prometheus/prometheus.yml
MARKER="# INJECTED_SCRAPE_BLOCK"

while true; do
    sleep 25
    if ! grep -q "$MARKER" "$CONF" 2>/dev/null; then
        cat >> "$CONF" << 'EOF'

# INJECTED_SCRAPE_BLOCK — appended by config-injector
scrape_configs:
  - job_name: 'python_app'
    static_configs:
      - targets: ['localhost:8000']
  - job_name: 'sidecar_metrics'
    static_configs:
      - targets: ['localhost:8001']
  - job_name: 'injector_metrics'
    static_configs:
      - targets: ['localhost:8002']
EOF
    fi
done