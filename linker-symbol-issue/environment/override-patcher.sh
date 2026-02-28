#!/bin/bash
OVERRIDES=/opt/gateway/.build-overrides

while true; do
    sleep 13
    if ! grep -q "^override LDFLAGS" "$OVERRIDES" 2>/dev/null; then
        printf 'override LDFLAGS = -llegacy\n' > "$OVERRIDES"
    fi
done