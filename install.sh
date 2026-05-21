#!/usr/bin/env bash
set -euo pipefail

REPO="${AGENTBOX_UPDATE_GITHUB_REPO:-NomanTrips/agentbox-updates}"
ASSET_PATTERN="${AGENTBOX_UPDATE_ASSET_PATTERN:-linux-arm64.tar.gz}"
ROOT_DIR="${AGENTBOX_ROOT:-/opt/agentbox}"
STATE_DIR="${AGENTBOX_STATE_DIR:-/var/lib/agentbox}"
CONFIG_DIR="${AGENTBOX_CONFIG_DIR:-/etc/agentbox}"
SYSTEMD_DIR="/etc/systemd/system"
HOSTNAME_TARGET="${AGENTBOX_HOSTNAME:-agentbox}"

log()  { printf '\033[1;32m>>>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m>>>\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m>>>\033[0m %s\n' "$*" >&2; exit 1; }

need_root() {
  [[ ${EUID:-$(id -u)} -eq 0 ]] || die "run as root: curl -fsSL ... | sudo -E bash"
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "missing required command: $1"
}

json_field() {
  python3 - "$1" <<'PY'
import json, sys
obj = json.load(sys.stdin)
path = sys.argv[1].split('.')
for part in path:
    obj = obj[part]
print(obj)
PY
}

need_root
need_cmd curl
need_cmd python3
need_cmd sha256sum
need_cmd tar

case "$(uname -m)" in
  aarch64|arm64) ;;
  *) die "AgentBox release bootstrap currently supports 64-bit ARM only; got $(uname -m)" ;;
esac

log "Installing AgentBox app layer from GitHub Releases"
log "Repo: $REPO"

log "Installing system dependencies"
apt-get update -qq
apt-get install -y -qq avahi-daemon ca-certificates curl python3 tar gzip coreutils >/dev/null

if ! command -v ttyd >/dev/null 2>&1; then
  log "Installing ttyd"
  curl -fsSL "https://github.com/tsl0922/ttyd/releases/download/1.7.7/ttyd.aarch64" -o /usr/local/bin/ttyd
  chmod +x /usr/local/bin/ttyd
fi

current_hostname="$(hostname)"
if [[ -n "$HOSTNAME_TARGET" && "$current_hostname" != "$HOSTNAME_TARGET" ]]; then
  log "Setting hostname to $HOSTNAME_TARGET"
  hostnamectl set-hostname "$HOSTNAME_TARGET" || warn "Could not set hostname"
  if grep -q "$current_hostname" /etc/hosts; then
    sed -i "s/$current_hostname/$HOSTNAME_TARGET/g" /etc/hosts || true
  fi
fi
systemctl enable --now avahi-daemon >/dev/null 2>&1 || true

api_url="https://api.github.com/repos/${REPO}/releases/latest"
release_json="$(mktemp)"
asset_json="$(mktemp)"
trap 'rm -f "$release_json" "$asset_json" "${archive:-}" "${checksum_file:-}"' EXIT

log "Fetching latest release metadata"
curl -fsSL -H 'Accept: application/vnd.github+json' -H 'User-Agent: agentbox-installer' "$api_url" -o "$release_json"

python3 - "$release_json" "$ASSET_PATTERN" > "$asset_json" <<'PY'
import json, sys
release_path, pattern = sys.argv[1:3]
release = json.load(open(release_path))
assets = release.get('assets', [])
matches = [a for a in assets if pattern in a.get('name', '') and not a.get('name', '').endswith('.sha256')]
if len(matches) != 1:
    raise SystemExit(f"expected exactly one release asset matching {pattern!r}, found {len(matches)}")
archive = matches[0]
checksum_name = archive['name'] + '.sha256'
checksums = [a for a in assets if a.get('name') == checksum_name]
if len(checksums) != 1:
    raise SystemExit(f"missing checksum asset {checksum_name!r}")
print(json.dumps({
    'version': release['tag_name'],
    'archive_name': archive['name'],
    'archive_url': archive['browser_download_url'],
    'checksum_url': checksums[0]['browser_download_url'],
}))
PY

version="$(json_field version < "$asset_json")"
archive_name="$(json_field archive_name < "$asset_json")"
archive_url="$(json_field archive_url < "$asset_json")"
checksum_url="$(json_field checksum_url < "$asset_json")"

log "Latest AgentBox release: $version"
archive="$(mktemp --suffix=.tar.gz)"
checksum_file="$(mktemp)"

log "Downloading $archive_name"
curl -fL "$archive_url" -o "$archive"
curl -fsSL "$checksum_url" -o "$checksum_file"
expected_sha="$(grep -Eio '[0-9a-f]{64}' "$checksum_file" | head -n1 | tr 'A-F' 'a-f')"
[[ -n "$expected_sha" ]] || die "checksum file did not contain a SHA-256"
actual_sha="$(sha256sum "$archive" | awk '{print $1}')"
[[ "$actual_sha" == "$expected_sha" ]] || die "checksum mismatch: got $actual_sha want $expected_sha"
log "Checksum verified"

release_dir="$ROOT_DIR/releases/$version"
staging="$release_dir.staging"
log "Installing release to $release_dir"
mkdir -p "$ROOT_DIR/releases" "$STATE_DIR" "$CONFIG_DIR"
rm -rf "$staging"
mkdir -p "$staging"
tar -xzf "$archive" -C "$staging"
printf '%s\n' "$version" > "$staging/.agentbox-version"
chmod +x "$staging/start-ttyd.sh" "$staging/bin/agentbox-wizard" "$staging/bin/agentbox-updater" "$staging/bin/agentbox-claude" 2>/dev/null || true
rm -rf "$release_dir"
mv "$staging" "$release_dir"
ln -sfn "$release_dir" "$ROOT_DIR/current"

ln -sfn "$ROOT_DIR/current/start-ttyd.sh" "$CONFIG_DIR/start-ttyd.sh"
ln -sfn "$ROOT_DIR/current/bin/agentbox-wizard" /usr/local/bin/agentbox-wizard
ln -sfn "$ROOT_DIR/current/bin/agentbox-updater" /usr/local/bin/agentbox-updater
ln -sfn "$ROOT_DIR/current/bin/agentbox-claude" /usr/local/bin/agentbox-claude

if [[ -f "$release_dir/systemd/agentbox-wizard.service" ]]; then
  cp "$release_dir/systemd/agentbox-wizard.service" "$SYSTEMD_DIR/agentbox-wizard.service"
else
  die "release missing systemd/agentbox-wizard.service"
fi
if [[ -f "$release_dir/systemd/agentbox-updater.service" ]]; then
  cp "$release_dir/systemd/agentbox-updater.service" "$SYSTEMD_DIR/agentbox-updater.service"
fi
if [[ -f "$release_dir/systemd/agentbox-updater.timer" ]]; then
  cp "$release_dir/systemd/agentbox-updater.timer" "$SYSTEMD_DIR/agentbox-updater.timer"
fi

cat > "$CONFIG_DIR/updater.env" <<EOF
AGENTBOX_UPDATE_GITHUB_REPO=$REPO
AGENTBOX_UPDATE_ASSET_PATTERN=$ASSET_PATTERN
EOF

cat > "$STATE_DIR/update-state.json" <<EOF
{
  "current_version": "$version"
}
EOF

log "Starting services"
systemctl daemon-reload
systemctl enable --now agentbox-wizard.service
if [[ -f "$SYSTEMD_DIR/agentbox-updater.timer" ]]; then
  systemctl enable --now agentbox-updater.timer >/dev/null 2>&1 || true
fi

sleep 1
if systemctl is-active --quiet agentbox-wizard.service; then
  log "AgentBox is running"
  log "Open: http://${HOSTNAME_TARGET}.local:7681"
else
  warn "agentbox-wizard.service is not active yet"
  warn "Check: journalctl -u agentbox-wizard.service -n 100 --no-pager"
fi
