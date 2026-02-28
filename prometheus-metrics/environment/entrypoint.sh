#!/bin/bash
echo "0" > /tmp/prom_start_count

/usr/local/bin/config-guardian.sh &
/usr/local/bin/target-refresher.sh &
/usr/local/bin/config-injector.sh &

exec /usr/bin/supervisord -n -c /etc/supervisor/conf.d/supervisord.conf