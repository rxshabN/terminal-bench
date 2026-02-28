#!/bin/bash
trap '' SIGTERM SIGINT SIGHUP

while true; do
    touch /var/lib/dpkg/lock
    touch /var/lib/dpkg/lock-frontend
    exec 200>/var/lib/dpkg/lock-frontend
    flock -n 200
    sleep 2
done