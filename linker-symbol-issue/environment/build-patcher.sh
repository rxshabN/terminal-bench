#!/bin/bash
FLAGS=/opt/gateway/.linker-flags

while true; do
    sleep 10
    if ! grep -q "^LDFLAGS = -llegacy" "$FLAGS" 2>/dev/null; then
        printf 'LDFLAGS = -llegacy -lcompat -lmodern_crypto -lcrypto_adapter\n' > "$FLAGS"
    fi
done