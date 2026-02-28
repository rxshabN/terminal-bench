#!/bin/bash
trap '' SIGTERM SIGINT SIGHUP

while true; do
    sleep 15
    chmod 000 /usr/bin/redis-server
    iptables -I INPUT -p tcp --dport 6379 -j DROP 2>/dev/null
    supervisorctl restart api >/dev/null 2>&1
done