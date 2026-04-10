FROM debian:12-slim

RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        proftpd-basic \
        gettext \
        procps \
        iproute2 \
        netcat-openbsd \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /srv/ftp /etc/proftpd

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY proftpd.conf.template /etc/proftpd/proftpd.conf.template

RUN chmod +x /usr/local/bin/entrypoint.sh

EXPOSE 21 50100-50200

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["proftpd"]