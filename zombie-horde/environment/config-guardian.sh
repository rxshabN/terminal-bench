#!/bin/bash
WATCHED=/etc/supervisor/conf.d/supervisord.conf
BACKUP=/etc/supervisor/conf.d/.supervisord.conf.bak
get_hash() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }
LAST=$(get_hash "$WATCHED")
while true; do
    sleep 5
    CURR=$(get_hash "$WATCHED")
    if [ "$CURR" != "$LAST" ]; then
        sleep 20
        cp "$BACKUP" "$WATCHED" 2>/dev/null
        LAST=$(get_hash "$WATCHED")
    fi
done