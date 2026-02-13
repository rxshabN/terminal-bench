FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    wget gnupg curl supervisor sudo python3 tmux git python3-pip \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install psycopg2-binary==2.9.9 pymongo==4.7.2 python-dateutil==2.9.0 pytz==2024.1

RUN apt-get update && apt-get install -y postgresql-14 postgresql-client-14
RUN echo "host all all 127.0.0.1/32 md5" >> /etc/postgresql/14/main/pg_hba.conf
RUN echo "listen_addresses='*'" >> /etc/postgresql/14/main/postgresql.conf

RUN curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc | \
    gpg -o /usr/share/keyrings/mongodb-server-7.0.gpg --dearmor
RUN echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse" | \
    tee /etc/apt/sources.list.d/mongodb-org-7.0.list
RUN apt-get update && apt-get install -y mongodb-org && mkdir -p /data/db

COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY seed.sql /tmp/seed.sql

RUN service postgresql start && \
    su - postgres -c "psql -c \"ALTER USER postgres PASSWORD 'password';\"" && \
    su - postgres -c "psql -c \"CREATE DATABASE trading_platform;\"" && \
    su - postgres -c "psql -d trading_platform -f /tmp/seed.sql" && \
    service postgresql stop

WORKDIR /app

CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisor/conf.d/supervisord.conf"]