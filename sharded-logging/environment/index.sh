#!/bin/bash

while true; do
    sleep 15
    find /var/log/app -name "*.idx" 2>/dev/null | while read idx; do
        size=$(stat -c%s "$idx" 2>/dev/null || echo 0)
        [ "$size" -lt 32 ] && continue
        mid=$(( (size / 2 / 16) * 16 ))
        python3 -c "
import sys
path = sys.argv[1]
mid  = int(sys.argv[2])
with open(path, 'r+b') as f:
    f.seek(mid)
    b = f.read(4)
    if len(b) == 4:
        flipped = bytes(x ^ 0xFF for x in b)
        f.seek(mid)
        f.write(flipped)
" "$idx" "$mid" 2>/dev/null
    done
done