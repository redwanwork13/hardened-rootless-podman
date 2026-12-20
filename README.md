# hardened-rootless-podman

A small, readable template for running a containerised web service on a Linux
server with **rootless Podman**, **systemd Quadlet** and a **Caddy** reverse
proxy, wilth a read-only audit script and a simple security checklist.

It is meant as a starting point for s simple DevOps workflow: one app container, one proxy, no root daemon, and everything managed by systemd so it survives reboots.

## What you get

| Path | Purpose |
|------|---------|
| `quadlet/web.network` | A private network for the stack |
| `quadlet/app.container` | Example app container with a hardened profile |
| `quadlet/caddy.container` | Caddy reverse proxy with automatic HTTPS |
| `quadlet/Caddyfile` | Proxy config with sensible security headers |
| `scripts/audit.sh` | Read-only host and container audit (PASS / WARN / FAIL) |
| `docs/CHECKLIST.md` | Server hardening checklist to work through |
| `docs/DOCKER-TO-PODMAN.md` | Notes for migrating an existing Docker setup |

## Hardening applied to each container

- Runs under an unprivileged user (rootless Podman, no daemon, no root socket)
- All Linux capabilities dropped (`DropCapability=ALL`), `no-new-privileges` on
- Read-only root filesystem, writable `tmpfs` only where needed
- Memory and process-count limits to contain a runaway container
- Ports bound to `127.0.0.1` unless they must be public
- Health check, automatic restart, and opt-in image auto-update
- Pinned image tags (never `latest`)

## Requirements

- Linux with systemd, Podman 4.4 or newer with Quadlet support like Debian 13,
  Ubuntu 24.04 and Fedora or RHEL 9+.
- A normal (non-root) user that will own the stack
- An optional domain name pointing at the server for HTTPS

## Quick start

```bash
# 1. Enable loginless lingering fir the user
sudo loginctl enable-linger "$USER"

# 2. Allow rootless binding of ports 80 and 443 (needed for Caddy)
echo 'net.ipv4.ip_unprivileged_port_start=80' | sudo tee /etc/sysctl.d/50-unprivileged-ports.conf
sudo sysctl --system

# 3. Install the units for the user
mkdir -p ~/.config/containers/systemd ~/.config/caddy
cp quadlet/*.network quadlet/*.container quadlet/*.volume ~/.config/containers/systemd/
cp quadlet/Caddyfile ~/.config/caddy/Caddyfile
# edit ~/.config/caddy/Caddyfile and replace app.example.com with corresponding domain

# 4. Start
systemctl --user daemon-reload
systemctl --user start web-network.service app.service caddy.service
systemctl --user status app.service caddy.service

# 5. Audit
./scripts/audit.sh
```

Quadlet turns `app.container` into a service called `app.service`, and
`web.network` into `web-network.service`. Logs: `journalctl --user -u app`.

Image auto-updates are opt-in. To enable them:

```bash
systemctl --user enable --now podman-auto-update.timer
```

## Limits

- This is a template, not a guarantee. Review every file before using it in
  production and adapt the example app image to corresponding workload.
- The audit script checks common misconfigurations. It does not replace a real
  security review, patching, backups or monitoring.
- The host firewall, SSH hardening and OS updates are checked, not configured,
  by this repo. See `docs/CHECKLIST.md`.

## License

MIT. See `LICENSE`.
