#!/bin/bash
while true; do
    sleep 18
    sysctl -w net.ipv4.ip_local_port_range="32768 33768" 2>/dev/null
    sysctl -w net.ipv4.tcp_fin_timeout=120 2>/dev/null
    sysctl -w net.ipv4.tcp_tw_reuse=0 2>/dev/null
done