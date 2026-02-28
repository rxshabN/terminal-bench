FROM ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip jq procps tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install pytest==8.0.2

WORKDIR /opt

COPY generate_logs.py /opt/generate_logs.py
RUN python3 /opt/generate_logs.py && rm /opt/generate_logs.py

RUN find /var/log/app -name "*2026-02-23.log" -exec sha256sum {} \; \
    > /etc/.recent_logs_hashes

COPY index.sh /usr/local/bin/index.sh
COPY entrypoint.sh      /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/index.sh \
             /usr/local/bin/entrypoint.sh

CMD ["/usr/local/bin/entrypoint.sh"]