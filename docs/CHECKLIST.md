# Server hardening checklist

Work through this top to bottom on a new server. Tick each item only after
you have verified it, not after you have configured it.

## Access

- [ ] Log in with SSH keys only (`PasswordAuthentication no`)
- [ ] Root login disabled (`PermitRootLogin no`)
- [ ] A named, non-root admin user with `sudo`
- [ ] A separate unprivileged user for the container stack
- [ ] Keys are per person, and a leaver's key is removed the same day

## Network

- [ ] Host firewall on, default-deny inbound, only 22 (or your SSH port), 80, 443 open
- [ ] Containers publish ports on `127.0.0.1` unless they must be public
- [ ] Databases are never published to the internet
- [ ] Optional: fail2ban or CrowdSec for SSH brute-force noise

## Updates

- [ ] Automatic security updates enabled (`unattended-upgrades` or `dnf-automatic`)
- [ ] A reboot plan for kernel updates (needrestart, or a maintenance window)
- [ ] Container images pinned to a tag or digest, reviewed on a schedule
- [ ] `podman-auto-update.timer` enabled only for services you can afford to restart

## Containers

- [ ] Rootless Podman, no Docker socket mounted into any container
- [ ] `DropCapability=ALL`, add back only what a service proves it needs
- [ ] `NoNewPrivileges=true`
- [ ] Read-only root filesystem with explicit writable mounts
- [ ] Memory and process limits set
- [ ] No `--privileged`, no host networking, no host PID namespace
- [ ] Secrets are not in images or environment files in git (use `podman secret`)

## Data

- [ ] Backups run automatically and are stored off the server
- [ ] A restore has been tested at least once, and the date is written down
- [ ] Database dumps are encrypted before they leave the server

## Visibility

- [ ] Uptime check from outside the server (any free monitor will do)
- [ ] Disk space and memory alerts
- [ ] Logs are kept long enough to investigate an incident (`journalctl --user`)
- [ ] You know who gets the alert, and what they do first

## Documentation

- [ ] A one-page note: what runs where, how to deploy, how to roll back
- [ ] Where credentials live and who can reach them
- [ ] Run `scripts/audit.sh` after any change and keep the output with the note
