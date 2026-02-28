#!/bin/bash
COUNT=$(cat /tmp/restart_count 2>/dev/null || echo 0)
COUNT=$((COUNT + 1))
echo "$COUNT" > /tmp/restart_count
exec /usr/local/bin/data-processor