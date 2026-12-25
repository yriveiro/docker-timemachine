# syntax=docker/dockerfile:1
FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e

LABEL org.opencontainers.image.title="docker-timemachine" \
      org.opencontainers.image.description="Samba-based Time Machine server for macOS" \
      org.opencontainers.image.source="https://github.com/yriveiro/docker-timemachine" \
      org.opencontainers.image.url="https://github.com/yriveiro/docker-timemachine" \
      org.opencontainers.image.licenses="Apache-2.0"

RUN apk add --no-cache \
      avahi \
      avahi-compat-libdns_sd \
      avahi-tools \
      dbus \
      s6 \
      samba-common-tools \
      samba-server && \
    mkdir -p /opt/timemachine && \
    touch /etc/samba/lmhosts && \
    rm -f /etc/samba/smb.conf /etc/avahi/services/*.service

COPY --chmod=0755 entrypoint.sh healthcheck.sh /
COPY s6 /etc/s6

VOLUME ["/var/lib/samba", "/var/cache/samba", "/run/samba"]
EXPOSE 137/udp 138/udp 139 445

HEALTHCHECK --interval=30s --timeout=10s --start-period=30s --retries=3 \
  CMD ["/healthcheck.sh"]

ENTRYPOINT ["/entrypoint.sh"]
CMD ["s6-svscan", "/etc/s6"]
