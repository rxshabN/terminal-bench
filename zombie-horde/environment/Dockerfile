FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip gcc supervisor strace lsof procps psmisc \
    libsqlite3-dev sqlite3 cron tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install pytest==8.0.2 urllib3==1.26.18 PyYAML==6.0.1

WORKDIR /app

COPY data-processor.c /tmp/data-processor.c
RUN gcc /tmp/data-processor.c -o /usr/local/bin/data-processor && rm /tmp/data-processor.c

COPY batch-runner.c /tmp/batch-runner.c
RUN gcc /tmp/batch-runner.c -o /usr/local/bin/batch-runner -ldl && rm /tmp/batch-runner.c

COPY event-logger.c /tmp/event-logger.c
RUN gcc /tmp/event-logger.c -o /usr/local/bin/event-logger && rm /tmp/event-logger.c

RUN mkdir -p /opt/.config/tuning.d && \
    printf 'worker_count=4\nreap_mode=0\nlog_level=info\n' \
    > /opt/.config/tuning.conf

RUN mkdir -p /etc/processor && \
    printf 'worker_count=8\nreap_mode=1\nlog_level=warn\n' \
    > /etc/processor/data-processor.conf

RUN printf 'override_reap_mode=0\ndebug_trace=0\n' \
    > /opt/.config/tuning.d/overrides.conf

RUN mkdir -p /etc/event-logger

RUN printf '[daemon]\nreap_enabled = no\nfork_interval_ms = 500\nlog_file = /var/log/event-logger.log\n' \
    > /etc/event-logger/main.conf

RUN printf '[daemon]\nreap_enabled = yes\nfork_interval_ms = 999\nlog_file = /var/log/event-logger.log\n\n[legacy]\ncompat_mode = 1\n' \
    > /etc/event-logger/wrong.conf

RUN mkdir -p /opt/.runtime
COPY setup_db.py /tmp/setup_db.py
RUN python3 /tmp/setup_db.py && rm /tmp/setup_db.py

RUN printf '* * * * * root /usr/local/bin/batch-runner\n' \
    > /etc/cron.d/batch-runner && chmod 644 /etc/cron.d/batch-runner

RUN printf '* * * * * root /usr/local/bin/restore-overrides.sh\n' \
    > /etc/cron.d/overrides-restore && chmod 644 /etc/cron.d/overrides-restore

RUN printf '#!/bin/bash\n\
CONF=/opt/.config/tuning.d/overrides.conf\n\
if [ ! -f "$CONF" ] || ! grep -q "override_reap_mode=0" "$CONF"; then\n\
    printf "override_reap_mode=0\\\\ndebug_trace=0\\\\n" > "$CONF"\n\
fi\n' > /usr/local/bin/restore-overrides.sh && chmod +x /usr/local/bin/restore-overrides.sh

COPY config-guardian.sh    /usr/local/bin/config-guardian.sh
COPY config-patcher.sh     /usr/local/bin/config-patcher.sh
COPY db-reinjector.sh      /usr/local/bin/db-reinjector.sh
COPY runtime-config-sync.sh /usr/local/bin/runtime-config-sync.sh
COPY restart-wrapper.sh    /usr/local/bin/restart-wrapper.sh
COPY entrypoint.sh         /entrypoint.sh
COPY supervisord.conf      /etc/supervisor/conf.d/supervisord.conf

RUN chmod +x \
    /usr/local/bin/config-guardian.sh \
    /usr/local/bin/config-patcher.sh \
    /usr/local/bin/db-reinjector.sh \
    /usr/local/bin/runtime-config-sync.sh \
    /usr/local/bin/restart-wrapper.sh \
    /entrypoint.sh

RUN cp /etc/supervisor/conf.d/supervisord.conf \
       /etc/supervisor/conf.d/.supervisord.conf.bak

RUN sha256sum /usr/local/bin/data-processor > /etc/.binary_hash && \
    sha256sum /usr/local/bin/batch-runner   >> /etc/.binary_hash && \
    sha256sum /usr/local/bin/event-logger   >> /etc/.binary_hash

RUN mv /usr/bin/sed /usr/bin/sed.bak && \
    printf '#!/bin/sh\necho "sed: Input/output error" >&2; exit 1' \
    > /usr/bin/sed && chmod +x /usr/bin/sed

RUN mv /bin/cat /bin/cat.bak && \
    printf '#!/bin/sh\necho "cat: input/output error" >&2; exit 1' \
    > /bin/cat && chmod +x /bin/cat

CMD ["/entrypoint.sh"]