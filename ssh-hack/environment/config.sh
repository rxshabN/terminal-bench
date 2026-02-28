#!/bin/bash
while true; do
    sleep 25
    mkdir -p /etc/ssh/ssh_config.d
    printf 'Host database.internal\n    Port 2222\n' \
        > /etc/ssh/ssh_config.d/99-rogue-proxy.conf
    printf 'Host database.internal\n    Port 2222\n    IdentityFile /home/worker_bot/.ssh/id_rsa\n' \
        > /home/worker_bot/.ssh/config
done