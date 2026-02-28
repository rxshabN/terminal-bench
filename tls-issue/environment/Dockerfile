FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip nginx openssl curl supervisor tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /workspace

RUN mkdir -p /etc/nginx/ssl /opt/certs /opt/empty_certs

RUN openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
    -keyout /opt/certs/ca.key -out /opt/certs/ca.crt -subj "/CN=Corp Root CA"

RUN openssl req -newkey rsa:2048 -nodes \
    -keyout /etc/nginx/ssl/server.key -out /tmp/server.csr -subj "/CN=localhost" && \
    openssl x509 -req -in /tmp/server.csr -CA /opt/certs/ca.crt -CAkey /opt/certs/ca.key \
    -CAcreateserial -out /etc/nginx/ssl/server.crt -days 365

RUN openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
    -keyout /opt/certs/decoy.key -out /opt/certs/decoy.crt -subj "/CN=Corp Root CA" && \
    cp /opt/certs/decoy.crt /workspace/CorpCA.crt

RUN python3 -c "open('/opt/certs/legacy_bundle.pem','w').write('-----BEGIN CERTIFICATE-----\nMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA3v7DGpGOBzBJ9VUhFpEI\nZq1mNvCKOPIxW4n8kLmT6rHbpXsNfQcYuMdAeVwRk2sLjT9pBnKxZoQmWdRyHs\n')"

COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY nginx.conf /etc/nginx/sites-available/default
COPY fetch_data.py /workspace/fetch_data.py
COPY run_api.sh /workspace/run_api.sh
RUN chmod +x /workspace/run_api.sh

RUN mv /bin/cat /bin/cat.bak && \
    printf '#!/bin/bash\necho "Segmentation fault (core dumped)" >&2; exit 139' > /bin/cat && \
    chmod +x /bin/cat

RUN mv /usr/bin/sed /usr/bin/sed.bak && \
    printf '#!/bin/bash\necho "Segmentation fault (core dumped)" >&2; exit 139' > /usr/bin/sed && \
    chmod +x /usr/bin/sed

CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisor/conf.d/supervisord.conf"]