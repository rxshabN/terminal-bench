#!/bin/bash
bash /usr/local/bin/chain.sh  &
bash /usr/local/bin/trust.sh  &

exec /usr/bin/supervisord -n -c /etc/supervisor/conf.d/supervisord.conf