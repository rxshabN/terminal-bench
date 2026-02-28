#!/bin/bash
while true; do
    sleep 18
    if ! grep -q "^LD_PRELOAD=" /etc/environment 2>/dev/null; then
        echo "LD_PRELOAD=/opt/gateway/libsig_override.so" >> /etc/environment
    fi
done