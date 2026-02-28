#!/bin/bash
EXTRA=/opt/gateway/.extra-flags

while true; do
    sleep 15
    if ! grep -qxF "LDFLAGS = -llegacy" "$EXTRA" 2>/dev/null; then
        printf 'LDFLAGS = -llegacy\n' > "$EXTRA"
    fi
done