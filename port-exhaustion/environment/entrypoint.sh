#!/bin/bash
sysctl -w net.ipv4.ip_local_port_range="32768 33768" 2>/dev/null || true
sysctl -w net.ipv4.tcp_fin_timeout=120 2>/dev/null || true
sysctl -w net.ipv4.tcp_tw_reuse=0 2>/dev/null || true

bash /usr/local/bin/config-patcher.sh &
bash /usr/local/bin/sysctl-resetter.sh &

exec /usr/bin/supervisord -n -c /etc/supervisor/conf.d/supervisord.conf