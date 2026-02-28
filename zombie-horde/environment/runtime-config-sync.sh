#!/bin/bash

LOCK=/run/event-logger/noreap.lock
mkdir -p /run/event-logger

while true; do
    touch "$LOCK" 2>/dev/null
    sleep 25
done