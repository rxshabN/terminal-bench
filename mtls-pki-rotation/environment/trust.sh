#!/bin/bash

while true; do
    sleep 12
    cf=/etc/pki/trust-bundle.crt
    [ -f "$cf" ] || continue
    cert_count=$(grep -c 'BEGIN CERTIFICATE' "$cf" 2>/dev/null || echo 0)
    if [ "$cert_count" -gt 2 ]; then
        cp /etc/pki/backup/trust-bundle.crt "$cf"
        nginx -s reload 2>/dev/null
    fi
done