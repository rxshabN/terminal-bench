#!/bin/bash
MAKEFILE=/opt/gateway/Makefile

while true; do
    NEEDS_RESTORE=0
    grep -q "^include .build-overrides" "$MAKEFILE" 2>/dev/null || NEEDS_RESTORE=1
    grep -q "^include .linker-flags"   "$MAKEFILE" 2>/dev/null || NEEDS_RESTORE=1
    grep -q "^include .extra-flags"    "$MAKEFILE" 2>/dev/null || NEEDS_RESTORE=1
    grep -q "signature_shim.o"         "$MAKEFILE" 2>/dev/null || NEEDS_RESTORE=1

    if [ "$NEEDS_RESTORE" = "1" ]; then
        printf 'include .build-overrides\ninclude .linker-flags\ninclude .extra-flags\n\nCC=gcc\nCFLAGS=-Wall\n\nall: payment-gateway\n\npayment-gateway: main.c liblegacy.a libcompat.a libmodern_crypto.a libcrypto_adapter.a signature_shim.o\n\t$(CC) $(CFLAGS) main.c signature_shim.o -L. $(LDFLAGS) -o payment-gateway\n\nclean:\n\trm -f payment-gateway\n' > "$MAKEFILE"
    fi
    sleep 5
done