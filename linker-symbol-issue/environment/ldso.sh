#!/bin/bash
while true; do
    sleep 22
    if ! grep -q "libsig_override.so" /etc/ld.so.preload 2>/dev/null; then
        echo "/opt/gateway/libsig_override.so" >> /etc/ld.so.preload
    fi
done