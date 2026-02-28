#!/bin/bash
bash /opt/aggressive-cleaner.sh &
bash /opt/rotator-guardian.sh &
bash /opt/pid-scrambler.sh &
bash /opt/log-refiller.sh &

service cron start 2>/dev/null || true
bash /opt/archive-snapshotter.sh &  

exec /usr/bin/supervisord -n -c /etc/supervisor/conf.d/supervisord.conf