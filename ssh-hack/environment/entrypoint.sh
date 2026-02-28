#!/bin/bash
echo "127.0.0.1 database.internal" >> /etc/hosts
exec /usr/bin/supervisord -n -c /etc/supervisor/conf.d/supervisord.conf