#!/bin/bash

while true; do
    sleep 15
    for svc in gateway api db metrics; do
        cf=/etc/pki/${svc}-chain.crt
        [ -f "$cf" ] || continue
        cert_count=$(grep -c 'BEGIN CERTIFICATE' "$cf" 2>/dev/null || echo 0)
        if [ "$cert_count" -gt 1 ]; then
            awk '/BEGIN CERTIFICATE/{p=1; n++} p && n==1{print} /END CERTIFICATE/ && n==1{p=0}' \
                "$cf" > "${cf}.stripped"
            mv "${cf}.stripped" "$cf"
            nginx -s reload 2>/dev/null
        fi
    done
done