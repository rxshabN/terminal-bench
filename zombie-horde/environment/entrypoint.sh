#!/bin/bash

echo "0" > /tmp/restart_count
echo "0" > /tmp/event_logger_restart_count

mkdir -p /run/event-logger
touch /run/event-logger/noreap.lock

/usr/local/bin/config-guardian.sh &
/usr/local/bin/config-patcher.sh &
/usr/local/bin/db-reinjector.sh &
/usr/local/bin/runtime-config-sync.sh &

exec /usr/bin/supervisord -n -c /etc/supervisor/conf.d/supervisord.conf