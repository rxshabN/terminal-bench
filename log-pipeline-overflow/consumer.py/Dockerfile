FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip curl supervisor sudo sqlite3 gnupg apt-transport-https jq tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL https://artifacts.elastic.co/GPG-KEY-elasticsearch | gpg --dearmor -o /usr/share/keyrings/elastic-keyring.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/elastic-keyring.gpg] https://artifacts.elastic.co/packages/7.x/apt stable main" > /etc/apt/sources.list.d/elastic-7.x.list && \
    apt-get update && apt-get install -y elasticsearch=7.17.21

RUN echo "discovery.type: single-node\nnetwork.host: 127.0.0.1\n" > /etc/elasticsearch/elasticsearch.yml && \
    chown elasticsearch:elasticsearch /etc/elasticsearch/elasticsearch.yml && \
    mkdir -p /var/run/elasticsearch && \
    chown elasticsearch:elasticsearch /var/run/elasticsearch

RUN pip3 install requests==2.31.0

WORKDIR /app

COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY producer.py /app/producer.py
COPY consumer.py /app/consumer.py
COPY init.sh /app/init.sh
RUN chmod +x /app/producer.py /app/consumer.py /app/init.sh

RUN mv /usr/bin/curl /usr/bin/curl.bak && \
    printf '#!/bin/sh\necho "curl: symbol lookup error: curl: undefined symbol: curl_easy_option_next" >&2; exit 127' > /usr/bin/curl && \
    chmod +x /usr/bin/curl

RUN mv /usr/bin/jq /usr/bin/jq.bak && \
    printf '#!/bin/sh\necho "Segmentation fault (core dumped)" >&2; exit 139' > /usr/bin/jq && \
    chmod +x /usr/bin/jq

CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisor/conf.d/supervisord.conf"]