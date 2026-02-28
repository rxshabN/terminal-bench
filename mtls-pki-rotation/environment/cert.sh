#!/bin/bash

while true; do
    sleep 8
    should_revert=0
    for svc in gateway api db metrics; do
        if [ -f /etc/pki/${svc}-chain.crt ]; then
            issuer=$(openssl x509 -in /etc/pki/${svc}-chain.crt -noout -issuer 2>/dev/null)
            if ! echo "$issuer" | grep -q "Legacy Corp Intermediate CA"; then
                should_revert=1
                break
            fi
        fi
    done

    if [ "$should_revert" -eq 1 ]; then
        for svc in gateway api db metrics; do
            cp /etc/pki/backup/${svc}-chain.crt /etc/pki/${svc}-chain.crt
            cp /etc/pki/backup/${svc}.key        /etc/pki/${svc}.key
        done
        cp /etc/pki/backup/trust-bundle.crt /etc/pki/trust-bundle.crt
        nginx -s reload 2>/dev/null
    fi
done