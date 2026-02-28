FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip wget tar procps supervisor curl jq tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install prometheus_client==0.20.0 requests==2.31.0 pyyaml==6.0.1

WORKDIR /app

RUN wget -q https://github.com/prometheus/prometheus/releases/download/v2.51.1/prometheus-2.51.1.linux-amd64.tar.gz && \
    tar xfz prometheus-*.tar.gz && \
    mv prometheus-2.51.1.linux-amd64 /opt/prometheus && \
    rm prometheus-*.tar.gz && \
    mkdir -p /etc/prometheus/rules/archive \
             /etc/prometheus/targets \
             /var/lib/prometheus

COPY app.py              /app/app.py
COPY sidecar.py          /app/sidecar.py
COPY metrics-injector.py /app/metrics-injector.py

COPY prometheus.yml                    /etc/prometheus/prometheus.yml
COPY cardinality.yml                   /etc/prometheus/rules/cardinality.yml
COPY alerts.yml                        /etc/prometheus/rules/alerts.yml
COPY legacy.yml          /etc/prometheus/rules/archive/legacy.yml

COPY sidecar.json /etc/prometheus/targets/sidecar.json
RUN cp /etc/prometheus/targets/sidecar.json \
       /etc/prometheus/targets/.sidecar.json.bak

RUN cp /etc/prometheus/prometheus.yml \
       /etc/prometheus/.prometheus.yml.bak && \
    cp /etc/prometheus/rules/cardinality.yml \
       /etc/prometheus/rules/.cardinality.yml.bak && \
    cp /etc/prometheus/rules/alerts.yml \
       /etc/prometheus/rules/.alerts.yml.bak && \
    cp /etc/prometheus/rules/archive/legacy.yml \
       /etc/prometheus/rules/archive/.legacy.yml.bak

COPY config-guardian.sh  /usr/local/bin/config-guardian.sh
COPY target-refresher.sh /usr/local/bin/target-refresher.sh
COPY config-injector.sh  /usr/local/bin/config-injector.sh
COPY run_prom.sh         /opt/prometheus/run_prom.sh
COPY entrypoint.sh       /entrypoint.sh
COPY supervisord.conf    /etc/supervisor/conf.d/supervisord.conf

RUN chmod +x \
    /usr/local/bin/config-guardian.sh \
    /usr/local/bin/target-refresher.sh \
    /usr/local/bin/config-injector.sh \
    /opt/prometheus/run_prom.sh \
    /entrypoint.sh

RUN mv /usr/bin/curl /usr/bin/curl.bak && \
    printf '#!/bin/sh\necho "curl: (7) Failed to connect: Operation not permitted" >&2; exit 7' \
    > /usr/bin/curl && chmod +x /usr/bin/curl

RUN mv /usr/bin/jq /usr/bin/jq.bak && \
    printf '#!/bin/sh\necho "Segmentation fault (core dumped)" >&2; exit 139' \
    > /usr/bin/jq && chmod +x /usr/bin/jq

CMD ["/entrypoint.sh"]