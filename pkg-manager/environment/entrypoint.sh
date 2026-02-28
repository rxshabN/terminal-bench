#!/bin/bash
service cron start
/usr/local/bin/apt.sh &
exec sleep infinity