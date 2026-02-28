FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip curl supervisor sudo redis-server nginx jq gawk cron less \
    tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install redis==5.0.1

WORKDIR /app

COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY nginx.conf /etc/nginx/sites-available/default
COPY metrics.conf /etc/nginx/conf.d/metrics.conf
COPY redis-custom.conf /etc/redis/custom.conf
COPY fw-check /etc/cron.d/fw-check
COPY api.py /app/api.py
COPY rogue.sh /app/rogue.sh

RUN chmod +x /app/api.py /app/rogue.sh
RUN chmod 644 /etc/cron.d/fw-check

RUN chmod 000 /usr/bin/redis-server

RUN mv /usr/bin/tail /usr/bin/tail.bak && \
    printf '#!/bin/bash\necho "Segmentation fault (core dumped)" >&2; exit 139' > /usr/bin/tail && \
    chmod +x /usr/bin/tail

RUN mv /bin/cat /bin/cat.bak && \
    printf '#!/bin/bash\necho "Segmentation fault (core dumped)" >&2; exit 139' > /bin/cat && \
    chmod +x /bin/cat

RUN mv /usr/bin/less /usr/bin/less.bak && \
    printf '#!/bin/bash\necho "Segmentation fault (core dumped)" >&2; exit 139' > /usr/bin/less && \
    chmod +x /usr/bin/less

RUN mv /usr/bin/sed /usr/bin/sed.bak && \
    printf '#!/bin/bash\necho "Segmentation fault (core dumped)" >&2; exit 139' > /usr/bin/sed && \
    chmod +x /usr/bin/sed

CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisor/conf.d/supervisord.conf"]