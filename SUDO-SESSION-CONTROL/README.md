# SUDO-SESSION-CONTROL

`sudo-session` controls the sudo authentication-cache duration for the current
user. It writes one validated, user-scoped sudoers drop-in only when `set` is
chosen interactively:

    Defaults:<user> timestamp_timeout=<minutes>

The tool never reads, stores, or transmits a sudo password. `lock` runs
`sudo -k` for the current terminal; `reset` removes only the YESKO-managed
drop-in and returns to the system's existing sudo policy.

Examples:

    sudo-session status
    sudo-session set 15
    sudo-session lock
    sudo-session reset
