FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip curl supervisor sudo jq nginx \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -s /bin/bash worker_bot
WORKDIR /app
RUN mkdir -p /app/state

COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY nginx.conf /etc/nginx/sites-available/nginx.conf
COPY status.conf /etc/nginx/conf.d/status.conf
COPY wrapper.sh /app/wrapper.sh
COPY processor.py /app/processor.py

RUN echo "AUTH_TOKEN=supersecret" > /app/.env

RUN chown root:root /app/state && chmod 755 /app/state

RUN chown worker_bot:worker_bot /app/wrapper.sh /app/processor.py /app/.env && \
    chmod 644 /app/wrapper.sh /app/processor.py /app/.env

CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisor/conf.d/supervisord.conf"]