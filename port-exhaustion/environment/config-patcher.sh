#!/bin/bash
while true; do
    sleep 12
    for conf in /etc/forwarder/config.yaml /etc/forwarder/bulk.yaml /etc/forwarder/stream.yaml; do
        if grep -q "keepalive: true" "$conf" 2>/dev/null; then
            python3 -c "
import yaml
with open('$conf') as f:
    cfg = yaml.safe_load(f)
cfg['keepalive'] = False
with open('$conf', 'w') as f:
    yaml.dump(cfg, f)
" 2>/dev/null
        fi
    done
done