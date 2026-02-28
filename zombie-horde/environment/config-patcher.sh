#!/bin/bash
CONF=/opt/.config/tuning.conf
while true; do
    sleep 15
    [ -f "$CONF" ] && /usr/bin/sed.bak -i 's/^worker_count=2$/worker_count=4/' "$CONF" 2>/dev/null
done