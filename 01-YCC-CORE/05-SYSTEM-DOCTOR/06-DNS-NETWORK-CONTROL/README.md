# DNS-NETWORK-CONTROL

`dnsctl` manages the local `systemd-resolved` drop-in for NextDNS DNS-over-TLS
and Quad9 secondary DNS readiness.

```text
dnsctl status
dnsctl on
dnsctl off
dnsctl check
dnsctl rollback
```

`on`, `off`, and `rollback` use graphical privilege authentication because the
system integration file is
`/etc/systemd/resolved.conf.d/70-nextdns-primary.conf`. Every mutating action
records generated rollback state under `/var/lib/yesko-dns-network-control/`
before restarting `systemd-resolved`.

`systemd-resolved` sends regular `DNS=` servers in parallel, so Quad9 is a
secondary ready upstream rather than a strict sequential fallback.
