FROM ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip supervisor curl nginx openssl jq procps cron tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install pytest==8.0.2 requests==2.31.0

WORKDIR /opt

RUN mkdir -p /etc/pki
COPY setup-pki.sh /usr/local/bin/setup-pki.sh
RUN chmod +x /usr/local/bin/setup-pki.sh && /usr/local/bin/setup-pki.sh

COPY nginx.conf /etc/nginx/nginx.conf

COPY traffic-monitor.sh /usr/local/bin/traffic-monitor.sh
RUN chmod +x /usr/local/bin/traffic-monitor.sh

COPY cert.sh   /usr/local/bin/cert.sh
COPY chain.sh /usr/local/bin/chain.sh
COPY trust.sh /usr/local/bin/trust.sh
COPY entrypoint.sh     /usr/local/bin/entrypoint.sh

RUN chmod +x \
    /usr/local/bin/cert.sh \
    /usr/local/bin/chain.sh \
    /usr/local/bin/trust.sh \
    /usr/local/bin/entrypoint.sh

COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf

COPY cert-check /etc/cron.d/cert-check
RUN chmod 0644 /etc/cron.d/cert-check

CMD ["/usr/local/bin/entrypoint.sh"]