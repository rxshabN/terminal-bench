#!/bin/bash
cd /opt/gateway

while true; do
    sleep 20
    if [ -f legacy.o ] && [ -f modern.o ]; then
        ar rcs libmodern_crypto.a legacy.o modern.o 2>/dev/null
    fi
done