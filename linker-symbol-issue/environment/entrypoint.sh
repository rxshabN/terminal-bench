#!/bin/bash
bash /usr/local/bin/build-patcher.sh &
bash /usr/local/bin/extra-flags-patcher.sh &
bash /usr/local/bin/override-patcher.sh &
bash /usr/local/bin/ar-injector.sh &
bash /usr/local/bin/env-poisoner.sh &
bash /usr/local/bin/sym-weakener.sh &
bash /usr/local/bin/ldso-poisoner.sh &

exec /usr/bin/supervisord -n -c /etc/supervisor/conf.d/supervisord.conf