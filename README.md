# pve-zfs-monitor

Lightweight Go-based ZFS and NVMe health monitoring for Proxmox VE, with planned Observium integration and independent alert notifications.

> **Experimental / not production-ready.** Read-only ZFS and SMART/NVMe diagnostic collectors exist, and an offline alert-decision library is being developed. Automatic polling, durable alert state, Observium/mail delivery and production-safe deployment are **not** implemented. Do not replace existing monitoring.

## Current functionality

- Small read-only Go CLI checking health states of local ZFS pools.
- `status` and `check` commands, with optional `--json`.
- `topology --json` for read-only ZFS vdev topology, error counters and scrub metadata (diagnostic).
- `devices --json` for block inventory, ZFS-to-disk correlation and read-only SMART/NVMe health (diagnostic).
- Offline `internal/monitor` alert transition/deduplication logic (not wired into the CLI, no delivery) — see [P2 readiness](docs/p2-alert-readiness.md).
- Offline alert decision engine (`internal/monitor`), Observium schema v2 export (`internal/observium`), durable outbox (`internal/delivery`, `internal/outbox` on Linux), and mail formatting with `FakeTransport` — see [P3 architecture](docs/p3-observium-mail.md). **Not lab-verified** on live Observium or Proxmox mail; system mail remains a disabled prototype.
- **P4 lab single-run orchestration** (`monitor run-once --lab`) on Linux with durable state/outbox — see [lab orchestration](docs/p4/lab-orchestration.md). **Experimental; not production-validated** on live hardware until a signed lab release is installed.
- No daemon, no port, no automatic polling or notification, no disk or pool changes.
- Zero third-party Go dependencies.

### Local build

Requires Go 1.23+ to build; running a compiled binary does not require Go.

```sh
go test ./...
go vet ./...
CGO_ENABLED=0 go build -trimpath -o pve-zfs-monitor ./cmd/pve-zfs-monitor
./pve-zfs-monitor version
./pve-zfs-monitor status --json
./pve-zfs-monitor check
```

On Proxmox, the read-only `/usr/sbin/zpool list -H -o name,health` command must be available. Run using an account with sufficient permissions. This initial command checks **pool-level health only**, not mirror member state, SMART attributes, scrub progress or alerts.

Exit codes for `check`: `0` = all reported pools ONLINE, `2` = known unhealthy state, `3` = unknown or collection error. `status` returns success after displaying collected data, even when a pool is degraded; monitoring should use `check`.

## Experimental binary install (Proxmox VE 8.x / 9.x)

> **Pre-release / not production-ready.** Use only on disposable or lab nodes. No systemd timer, SMTP, Observium, or listening ports are installed.

Official **lab** builds are signed (Ed25519 manifest). Install **does not** require Git, Go, or compilers on the node.

| Item | Value |
|------|--------|
| Release base (HTTPS, no `/lab` suffix) | `https://faridze.github.io/pve-zfs-monitor` |
| Architectures | `linux/amd64`, `linux/arm64` |
| Install path | `/usr/local/bin/pve-zfs-monitor` |
| Rollback copy | `/usr/local/bin/pve-zfs-monitor.previous` |
| Trust fingerprint (lab public key) | `sha256:1307dc2b092cd88dde7f27461f3c5f48620889f870b25fe5515f427e54e14c8a` |

After a maintainer publishes version `VERSION` (example: `1.0.0-rc3`) to Pages **and** attaches the same signed files to the matching **GitHub pre-release** (`vVERSION`), use:

### One-time install (recommended: curl bootstrap)

Verify `install.sh` **before** running as root (digest from maintainer out-of-band; defense in depth below also checks `INSTALLER_SHA256`):

```bash
export RELEASE_BASE='https://faridze.github.io/pve-zfs-monitor'
export TRUST_KEY='/root/pve-zfs-monitor-trust/trusted-signing-key.pub.b64'

sudo install -d -m 0700 /root/pve-zfs-monitor-trust
curl --proto '=https' --tlsv1.2 --proto-redir '=https' -fsSL \
  -o "$TRUST_KEY" "$RELEASE_BASE/scripts/trusted-signing-key.pub.b64"
# Confirm fingerprint independently (must match table above):
openssl dgst -sha256 -binary "$TRUST_KEY" | openssl base64 -A | xargs -I{} echo "sha256:{}" 

curl --proto '=https' --tlsv1.2 --proto-redir '=https' -fsSL \
  -o install.sh.sha256 "$RELEASE_BASE/scripts/install.sh.sha256"
curl --proto '=https' --tlsv1.2 --proto-redir '=https' -fsSL \
  -o install.sh "$RELEASE_BASE/scripts/install.sh"
sha256sum -c install.sh.sha256

export INSTALLER_SHA256="$(awk '{print $1}' install.sh.sha256)"
sudo INSTALLER_SHA256="$INSTALLER_SHA256" bash install.sh \
  --channel lab --version VERSION \
  --release-base "$RELEASE_BASE" \
  --trust-key-file "$TRUST_KEY"
```

### Verify downloaded artifacts (offline or mirror)

From a signed bundle directory (e.g. extracted GitHub Release assets):

```bash
sha256sum -c SHA256SUMS
sudo PVE_ZFS_MONITOR_TRUST_KEY_FILE="$TRUST_KEY" \
  pve-zfs-monitor install-release \
  --manifest=./manifest.json \
  --signature=./manifest.json.sig.json \
  --binary=./pve-zfs-monitor-linux-amd64
```

### Update and rollback

```bash
pve-zfs-monitor update --check
sudo pve-zfs-monitor update
sudo pve-zfs-monitor update --dry-run
sudo pve-zfs-monitor rollback
```

Release metadata persists in `/etc/pve-zfs-monitor/release.conf` after install.

### Uninstall

```bash
sudo rm -f /usr/local/bin/pve-zfs-monitor /usr/local/bin/pve-zfs-monitor.previous
sudo rm -rf /etc/pve-zfs-monitor
```

### Post-install checks (read-only)

```bash
pve-zfs-monitor version --json
pve-zfs-monitor status --json
pve-zfs-monitor check
pve-zfs-monitor topology --json
pve-zfs-monitor devices --json
```

Lab **monitor run-once** requires a separate lab state directory and marker — see [docs/p4/lab-orchestration.md](docs/p4/lab-orchestration.md).

More detail: [docs/install.md](docs/install.md), [docs/github-pages-lab-install.md](docs/github-pages-lab-install.md), [docs/github-actions-lab-release.md](docs/github-actions-lab-release.md).

Maintainers publish via **Actions → Lab release (signed)** on `main` (manual approval in environment `lab-release-signing`). **Do not** run that workflow until release PRs are merged and version inputs are chosen.

See [architecture and phased delivery](docs/architecture.md) and [agent instructions](AGENTS.md). Later phases target:
1. Individual mirror member mapping, scrub details and NVMe health with fixtures.
2. Observium Unix Agent integration and an explicitly validated ingestion path.
3. Proxmox system-mail notifications and optional standalone SMTP with deduplication.
4. **P4 lab integration validation** ([docs/p4/](docs/p4/integration-inventory.md)) on disposable PVE/Observium VMs; then Debian packaging, safe installation and systemd timer ([architecture](docs/architecture.md)).

**Safety:** inspect the PR and test on a non-production Proxmox node before any deployment. See [SECURITY.md](SECURITY.md).

Licensed under Apache-2.0.
