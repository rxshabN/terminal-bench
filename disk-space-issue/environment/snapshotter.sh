#!/bin/bash

mkdir -p /var/backups
EPOCH=$(date +%s)
python3 -c "
with open('/var/backups/txn-snapshot-$EPOCH.bin', 'wb') as f:
    f.write(b'S' * 35 * 1024 * 1024)
" 2>/dev/null