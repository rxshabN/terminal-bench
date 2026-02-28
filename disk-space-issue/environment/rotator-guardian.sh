#!/bin/bash
while true; do
    sleep 5
    if ! pgrep -f "sloppy-rotator.sh" > /dev/null 2>&1; then
        sleep 15
        bash /opt/sloppy-rotator.sh &
    fi
done