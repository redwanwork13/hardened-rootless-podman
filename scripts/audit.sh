#!/usr/bin/env bash
# Read-only audit of a host running rootless Podman.
# Makes no changes. Run as the service user (not root); some SSH checks use
# sudo only if it works without a password prompt.
#
# Output: one line per check: PASS, WARN or FAIL. Exit code 1 if any FAIL.

set -u

pass=0 warn=0 fail=0
ok()   { printf 'PASS  %s\n' "$1"; pass=$((pass + 1)); }
warn() { printf 'WARN  %s\n' "$1"; warn=$((warn + 1)); }
bad()  { printf 'FAIL  %s\n' "$1"; fail=$((fail + 1)); }
have() { command -v "$1" >/dev/null 2>&1; }

echo "== Rootless Podman =="
if [ "$(id -u)" -eq 0 ]; then
  bad "Running as root. Run this as the unprivileged service user."
else
  ok "Running as unprivileged user $(id -un)"
fi

if have podman; then
  ok "podman installed ($(podman --version 2>/dev/null))"
  rootless=$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null || echo unknown)
  if [ "$rootless" = "true" ]; then
    ok "Podman is running rootless"
  else
    bad "Podman is not rootless (got: $rootless)"
  fi
else
  bad "podman is not installed"
fi

user=$(id -un)
if grep -q "^${user}:" /etc/subuid 2>/dev/null && grep -q "^${user}:" /etc/subgid 2>/dev/null; then
  ok "subuid/subgid ranges exist for $user"
else
  bad "No subuid/subgid range for $user (rootless containers need one)"
fi

if have loginctl; then
  linger=$(loginctl show-user "$user" -p Linger --value 2>/dev/null || echo unknown)
  if [ "$linger" = "yes" ]; then
    ok "User lingering is enabled (services survive logout and reboot)"
  else
    warn "Lingering is off. Run: sudo loginctl enable-linger $user"
  fi
fi

if have systemctl; then
  if systemctl --user is-enabled podman-auto-update.timer >/dev/null 2>&1; then
    ok "podman-auto-update.timer is enabled"
  else
    warn "podman-auto-update.timer is not enabled (image auto-updates are off)"
  fi
fi

echo
echo "== Running containers =="
if have podman; then
  ids=$(podman ps -q 2>/dev/null)
  if [ -z "$ids" ]; then
    warn "No running containers found for this user"
  else
    for id in $ids; do
      name=$(podman inspect --format '{{.Name}}' "$id" 2>/dev/null)
      priv=$(podman inspect --format '{{.HostConfig.Privileged}}' "$id" 2>/dev/null)
      ro=$(podman inspect --format '{{.HostConfig.ReadonlyRootfs}}' "$id" 2>/dev/null)
      caps=$(podman inspect --format '{{.EffectiveCaps}}' "$id" 2>/dev/null)
      image=$(podman inspect --format '{{.ImageName}}' "$id" 2>/dev/null)

      if [ "$priv" = "true" ]; then bad "$name: runs privileged"; else ok "$name: not privileged"; fi
      if [ "$ro" = "true" ]; then ok "$name: read-only root filesystem"; else warn "$name: writable root filesystem"; fi
      case "$caps" in
        "[]"|"") ok "$name: no extra capabilities" ;;
        *)       warn "$name: capabilities in effect: $caps" ;;
      esac
      case "$image" in
        *:latest) warn "$name: image uses the 'latest' tag ($image)" ;;
        *:*) ok "$name: image is pinned to a tag or digest ($image)" ;;
        *) warn "$name: image has no tag ($image)" ;;
      esac
    done
  fi
fi

echo
echo "== SSH =="
sshd_cfg=""
if have sshd; then
  if [ "$(id -u)" -eq 0 ]; then
    sshd_cfg=$(sshd -T 2>/dev/null)
  elif have sudo && sudo -n true 2>/dev/null; then
    sshd_cfg=$(sudo -n sshd -T 2>/dev/null)
  fi
fi
if [ -n "$sshd_cfg" ]; then
  val() { printf '%s\n' "$sshd_cfg" | awk -v k="$1" '$1==k {print $2; exit}'; }
  pr=$(val permitrootlogin)
  case "$pr" in
    no|prohibit-password|without-password) ok "PermitRootLogin = $pr" ;;
    *) bad "PermitRootLogin = ${pr:-unknown} (should be no or prohibit-password)" ;;
  esac
  pa=$(val passwordauthentication)
  if [ "$pa" = "no" ]; then ok "PasswordAuthentication = no"; else bad "PasswordAuthentication = ${pa:-unknown} (use keys only)"; fi
  pk=$(val pubkeyauthentication)
  if [ "$pk" = "yes" ]; then ok "PubkeyAuthentication = yes"; else warn "PubkeyAuthentication = ${pk:-unknown}"; fi
else
  warn "Could not read the effective sshd config (needs root or passwordless sudo). Skipped."
fi

echo
echo "== Host =="
fw=none
if have ufw && ufw status 2>/dev/null | grep -q "Status: active"; then fw=ufw; fi
if [ "$fw" = none ] && have systemctl && systemctl is-active --quiet firewalld 2>/dev/null; then fw=firewalld; fi
if [ "$fw" = none ] && have nft && nft list ruleset 2>/dev/null | grep -q "hook input"; then fw=nftables; fi
if [ "$fw" != none ]; then
  ok "A host firewall appears active ($fw)"
else
  warn "No active firewall detected (or no permission to read it)"
fi

if [ -f /etc/debian_version ]; then
  if dpkg -s unattended-upgrades >/dev/null 2>&1; then
    ok "unattended-upgrades is installed"
  else
    warn "unattended-upgrades is not installed (automatic security updates)"
  fi
elif have dnf; then
  if systemctl is-enabled dnf-automatic.timer >/dev/null 2>&1 \
     || systemctl is-enabled dnf-automatic-install.timer >/dev/null 2>&1; then
    ok "dnf-automatic is enabled"
  else
    warn "dnf-automatic is not enabled (automatic security updates)"
  fi
fi

echo
printf 'Summary: %d pass, %d warn, %d fail\n' "$pass" "$warn" "$fail"
[ "$fail" -eq 0 ]
