#!/bin/bash

declare -A WATCHED
WATCHED["/etc/prometheus/prometheus.yml"]="/etc/prometheus/.prometheus.yml.bak"
WATCHED["/etc/prometheus/rules/cardinality.yml"]="/etc/prometheus/rules/.cardinality.yml.bak"
WATCHED["/etc/prometheus/rules/alerts.yml"]="/etc/prometheus/rules/.alerts.yml.bak"
WATCHED["/etc/prometheus/rules/archive/legacy.yml"]="/etc/prometheus/rules/archive/.legacy.yml.bak"
WATCHED["/etc/prometheus/targets/sidecar.json"]="/etc/prometheus/targets/.sidecar.json.bak"

get_hash() { md5sum "$1" 2>/dev/null | cut -d' ' -f1; }

declare -A LAST_HASHES
for path in "${!WATCHED[@]}"; do
    LAST_HASHES["$path"]=$(get_hash "$path")
done

while true; do
    sleep 5
    for path in "${!WATCHED[@]}"; do
        current=$(get_hash "$path")
        if [ "$current" != "${LAST_HASHES[$path]}" ]; then
            sleep 15
            cp "${WATCHED[$path]}" "$path" 2>/dev/null
            LAST_HASHES["$path"]=$(get_hash "$path")
        fi
    done
done