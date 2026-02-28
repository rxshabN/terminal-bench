FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip sudo procps cron tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install pytest==8.0.2

WORKDIR /app

RUN apt-get update && \
    mkdir -p /var/backups/apt-cache && \
    cd /var/backups/apt-cache && \
    apt-get download tree

RUN echo "deb http://blackhole.local/ ubuntu main" > /etc/apt/sources.list

RUN printf '\nPackage: dummy-logger\nStatus: install ok half-configured\nPriority: optional\nSection: utils\nInstalled-Size: 10\nMaintainer: Admin\nArchitecture: all\nVersion: 1.0\nDescription: A broken dummy logger\n' >> /var/lib/dpkg/status

RUN printf '\nPackage: dummy-monitor\nStatus: install ok half-configured\nPriority: optional\nSection: utils\nInstalled-Size: 10\nMaintainer: Admin\nArchitecture: all\nVersion: 1.0\nDepends: dummy-logger\nDescription: A broken dummy monitor\n' >> /var/lib/dpkg/status

RUN mkdir -p /var/lib/dpkg/info && \
    printf '#!/bin/bash\necho "Dummy logger setup failed!"\nexit 1\n' > /var/lib/dpkg/info/dummy-logger.postinst && \
    chmod +x /var/lib/dpkg/info/dummy-logger.postinst

RUN printf '#!/bin/bash\n/usr/bin/nonexistent-binary --init\nexit $?\n' > /var/lib/dpkg/info/dummy-monitor.postinst && \
    chmod +x /var/lib/dpkg/info/dummy-monitor.postinst

COPY apt-lock-reset /etc/cron.d/apt-lock-reset
RUN chmod 644 /etc/cron.d/apt-lock-reset

COPY apt.sh /usr/local/bin/apt.sh
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /usr/local/bin/apt.sh /entrypoint.sh

RUN chmod 000 /var/backups/apt-cache/tree*.deb

RUN mv /bin/cat /bin/cat.bak && \
    printf '#!/bin/bash\necho "Segmentation fault (core dumped)" >&2; exit 139' > /bin/cat && \
    chmod +x /bin/cat

ENTRYPOINT ["/entrypoint.sh"]