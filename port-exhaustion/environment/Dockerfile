FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip supervisor iproute2 net-tools cron procps tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install requests==2.31.0 PyYAML==6.0.1

WORKDIR /opt

COPY api-server.py        /opt/api-server.py
COPY metrics-forwarder.py /opt/metrics-forwarder.py
COPY bulk-sender.py       /opt/bulk-sender.py
COPY stream-processor.py  /opt/stream-processor.py

RUN mkdir -p /etc/forwarder

RUN printf 'keepalive: false\npool_size: 1\n'   > /etc/forwarder/config.yaml
RUN printf 'keepalive: false\nforce_close: true\n' > /etc/forwarder/overrides.yaml
RUN printf 'keepalive: false\npool_size: 1\n'   > /etc/forwarder/bulk.yaml
RUN printf 'keepalive: false\npool_size: 1\n'   > /etc/forwarder/stream.yaml

COPY port-guardian.sh    /usr/local/bin/port-guardian.sh
COPY config-patcher.sh   /usr/local/bin/config-patcher.sh
COPY sysctl-resetter.sh  /usr/local/bin/sysctl-resetter.sh
COPY entrypoint.sh       /usr/local/bin/entrypoint.sh
COPY supervisord.conf    /etc/supervisor/conf.d/supervisord.conf

RUN chmod +x \
    /usr/local/bin/port-guardian.sh \
    /usr/local/bin/config-patcher.sh \
    /usr/local/bin/sysctl-resetter.sh \
    /usr/local/bin/entrypoint.sh

RUN printf '* * * * * root pgrep -f port-guardian.sh || /usr/local/bin/port-guardian.sh &\n' \
    > /etc/cron.d/forwarder-check && chmod 0644 /etc/cron.d/forwarder-check

RUN printf '* * * * * root pgrep -f port-guardian.sh || /usr/local/bin/port-guardian.sh &\n' \
    > /etc/cron.d/network-check && chmod 0644 /etc/cron.d/network-check

RUN printf '* * * * * root pgrep -f sysctl-resetter.sh || /usr/local/bin/sysctl-resetter.sh &\n' \
    > /etc/cron.d/sysctl-check && chmod 0644 /etc/cron.d/sysctl-check

CMD ["/usr/local/bin/entrypoint.sh"]