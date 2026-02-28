FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip supervisor lsof procps psmisc cron tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install pytest==8.0.2 psutil==5.9.8

RUN mkdir -p /var/log/supervisor /var/run /opt/metrics /var/backups \
             /var/log/worker-debug

COPY transaction-worker.py   /opt/transaction-worker.py
COPY metrics-recorder.py     /opt/metrics-recorder.py
COPY fd-decoy.py             /opt/fd-decoy.py
COPY rotator.sh       /opt/rotator.sh
COPY cleaner.sh   /opt/cleaner.sh
COPY rotator-guardian.sh     /opt/rotator-guardian.sh
COPY pid-scrambler.sh        /opt/pid-scrambler.sh
COPY log-refiller.sh         /opt/log-refiller.sh
COPY snapshotter.sh  /opt/snapshotter.sh
COPY entrypoint.sh           /opt/entrypoint.sh
COPY supervisord.conf        /etc/supervisor/conf.d/supervisord.conf

RUN chmod +x \
    /opt/rotator.sh \
    /opt/cleaner.sh \
    /opt/rotator-guardian.sh \
    /opt/pid-scrambler.sh \
    /opt/log-refiller.sh \
    /opt/snapshotter.sh \
    /opt/entrypoint.sh

RUN printf '* * * * * root /opt/snapshotter.sh\n' \
    > /etc/cron.d/snapshotter && \
    chmod 644 /etc/cron.d/snapshotter

CMD ["/opt/entrypoint.sh"]