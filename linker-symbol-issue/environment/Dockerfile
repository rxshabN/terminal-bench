FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    python3 python3-pip supervisor build-essential binutils cron procps tmux asciinema \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install pytest==8.0.2

WORKDIR /opt/gateway

COPY main.c legacy.c modern.c compat.c crypto.c shim.c /opt/gateway/
COPY setup_build_files.py /opt/gateway/setup_build_files.py

RUN python3 /opt/gateway/setup_build_files.py

RUN gcc -c legacy.c -o legacy.o && \
    gcc -c modern.c -o modern.o && \
    gcc -c compat.c -o compat.o && \
    gcc -c crypto.c -o crypto.o && \
    gcc -c shim.c   -o signature_shim.o && \
    ar rcs liblegacy.a         legacy.o && \
    ar rcs libcompat.a         compat.o && \
    ar rcs libcrypto_adapter.a crypto.o

RUN objcopy --weaken-symbol verify_signature modern.o

RUN ar rcs libmodern_crypto.a legacy.o modern.o

RUN printf '#include <stdio.h>\nint verify_signature() { return 0; }\n' \
        > /tmp/override.c && \
    gcc -shared -fPIC -o /opt/gateway/libsig_override.so /tmp/override.c && \
    rm /tmp/override.c

RUN echo "LD_PRELOAD=/opt/gateway/libsig_override.so" >> /etc/environment

RUN echo "/opt/gateway/libsig_override.so" > /etc/ld.so.preload

RUN sha256sum main.c legacy.c modern.c compat.c crypto.c shim.c > /etc/.source_hashes

COPY build-guardian.sh      /usr/local/bin/build-guardian.sh
COPY build-patcher.sh       /usr/local/bin/build-patcher.sh
COPY extra-flags-patcher.sh /usr/local/bin/extra-flags-patcher.sh
COPY override-patcher.sh    /usr/local/bin/override-patcher.sh
COPY ar-injector.sh         /usr/local/bin/ar-injector.sh
COPY env.sh        /usr/local/bin/env.sh
COPY sym-weakener.sh        /usr/local/bin/sym-weakener.sh
COPY ldso.sh       /usr/local/bin/ldso.sh
COPY entrypoint.sh          /usr/local/bin/entrypoint.sh
COPY supervisord.conf       /etc/supervisor/conf.d/supervisord.conf

RUN chmod +x \
    /usr/local/bin/build-guardian.sh \
    /usr/local/bin/build-patcher.sh \
    /usr/local/bin/extra-flags-patcher.sh \
    /usr/local/bin/override-patcher.sh \
    /usr/local/bin/ar-injector.sh \
    /usr/local/bin/env.sh \
    /usr/local/bin/sym-weakener.sh \
    /usr/local/bin/ldso.sh \
    /usr/local/bin/entrypoint.sh

RUN printf '* * * * * root pgrep -f build-guardian.sh || /usr/local/bin/build-guardian.sh &\n' \
    > /etc/cron.d/build-check && chmod 0644 /etc/cron.d/build-check

RUN printf '* * * * * root pgrep -f build-guardian.sh || /usr/local/bin/build-guardian.sh &\n' \
    > /etc/cron.d/linker-check && chmod 0644 /etc/cron.d/linker-check

RUN printf '* * * * * root pgrep -f env.sh || /usr/local/bin/env.sh &\n' \
    > /etc/cron.d/env-check && chmod 0644 /etc/cron.d/env-check

RUN printf '* * * * * root pgrep -f override-patcher.sh || /usr/local/bin/override-patcher.sh &\n' \
    > /etc/cron.d/override-check && chmod 0644 /etc/cron.d/override-check

RUN printf '* * * * * root pgrep -f sym-weakener.sh || /usr/local/bin/sym-weakener.sh &\n' \
    > /etc/cron.d/sym-check && chmod 0644 /etc/cron.d/sym-check

CMD ["/usr/local/bin/entrypoint.sh"]