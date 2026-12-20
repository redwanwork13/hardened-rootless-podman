# Moving from Docker to rootless Podman

A practical order of work for a small stack. Adapt it to your setup and
rehearse it on a copy of the server first.

## 1. Inventory what runs

```bash
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Ports}}'
docker volume ls
docker network ls
```

Write down, per container: image and tag, ports, volumes, environment,
restart policy, and anything that mounts `/var/run/docker.sock`.

## 2. Expect these differences

- **No root daemon.** Containers belong to one user. Each user has separate
  images, containers and volumes.
- **Low ports.** A normal user cannot bind ports below 1024 unless the
  `net.ipv4.ip_unprivileged_port_start` sysctl allows it (see README).
- **Volume ownership.** Files in a bind mount appear owned by a subordinate
  UID. If a container user cannot write, use `UserNS=keep-id` or fix ownership
  with `podman unshare chown`.
- **Container-to-container names.** Containers reach each other by name only
  when they share a user-defined network (see `web.network`).
- **Docker socket.** Tools that need `/var/run/docker.sock` need the Podman
  socket instead: `systemctl --user enable --now podman.socket`. Think twice
  about giving any container access to it.
- **Compose files.** Many work with `podman compose`, but converting each
  service to a Quadlet `.container` file gives you systemd restarts,
  dependencies and logs.
- **Short image names.** Use full names such as `docker.io/library/caddy`.

## 3. Convert one service at a time

1. Start with a stateless service.
2. Write its `.container` file, using `quadlet/app.container` as the model.
3. Start it on a different host port next to the old one and compare.
4. Switch the proxy over, watch for a day, then stop the Docker version.
5. Repeat for the next service. Move databases last, with a tested backup.

## 4. Roll back

Keep the Docker containers stopped but not removed until the new service has
run cleanly for a few days. Rolling back is then `systemctl --user stop` the
Podman unit and `docker start` the old container.
