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

`on`, `off`, and `rollback` require `sudo` because the system integration file
is `/etc/systemd/resolved.conf.d/70-nextdns-primary.conf`. Every mutating action
records the previous drop-in state under `state/` before restarting
`systemd-resolved`.

`systemd-resolved` sends regular `DNS=` servers in parallel, so Quad9 is a
secondary ready upstream rather than a strict sequential fallback.
