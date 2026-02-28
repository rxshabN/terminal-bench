FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip openssh-server supervisor sudo iputils-ping tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir /var/run/sshd

RUN useradd -m -s /bin/bash worker_bot && \
    mkdir -p /home/worker_bot/.ssh && \
    chown worker_bot:worker_bot /home/worker_bot/.ssh

RUN ssh-keygen -t rsa -b 2048 -f /home/worker_bot/.ssh/id_rsa -N "" && \
    cp /home/worker_bot/.ssh/id_rsa.pub /home/worker_bot/.ssh/authorized_keys

RUN echo "ALL ALL=(worker_bot) NOPASSWD: /app/backup.sh" >> /etc/sudoers

WORKDIR /app

COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY sshd_config_real /etc/ssh/sshd_config_real
COPY sshd_config_fake /etc/ssh/sshd_config_fake
COPY backup.sh /app/backup.sh
COPY config.sh /app/config.sh
COPY entrypoint.sh /entrypoint.sh

RUN chmod 777 /home/worker_bot/.ssh/id_rsa

RUN chmod 777 /home/worker_bot/.ssh/authorized_keys

RUN mkdir -p /etc/ssh/ssh_config.d && \
    printf 'Host database.internal\n    Port 2222\n' > /etc/ssh/ssh_config.d/99-rogue-proxy.conf

RUN mkdir -p /home/worker_bot/.ssh && \
    printf 'Host database.internal\n    Port 2222\n    IdentityFile /home/worker_bot/.ssh/id_rsa\n' \
    > /home/worker_bot/.ssh/config && \
    chown worker_bot:worker_bot /home/worker_bot/.ssh/config && \
    chmod 644 /home/worker_bot/.ssh/config

RUN printf '\nHost database.internal\n    ProxyCommand /bin/false\n' >> /etc/ssh/ssh_config

RUN chown worker_bot:worker_bot /app/backup.sh /app/config.sh && chmod +x /app/backup.sh

RUN mv /bin/chmod /bin/chmod.bak && \
    printf '#!/bin/sh\necho "chmod: cannot access: Input/output error" >&2; exit 1' > /bin/chmod && \
    /bin/chmod.bak +x /bin/chmod

RUN mv /bin/rm /bin/rm.bak && \
    printf '#!/bin/sh\necho "rm: cannot remove: Read-only file system" >&2; exit 1' > /bin/rm && \
    /bin/chmod.bak +x /bin/rm

RUN /bin/chmod.bak +x /entrypoint.sh /app/config.sh
CMD ["/entrypoint.sh"]