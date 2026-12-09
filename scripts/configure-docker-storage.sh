#!/usr/bin/env bash
set -euo pipefail

OPENWRT_DIR="${1:-$PWD}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
INIT="$OPENWRT_DIR/feeds/packages/utils/dockerd/files/dockerd.init"
CONFIG_SRC="$REPO_ROOT/files/etc/config/dockerd"
PREPARE_SRC="$REPO_ROOT/scripts/docker-storage-prepare.sh"

[[ -f "$INIT" ]] || {
  echo "ERROR: dockerd init script not found at $INIT"
  exit 1
}
[[ -f "$CONFIG_SRC" && -f "$PREPARE_SRC" ]] || {
  echo "ERROR: Docker storage overlay source files are missing"
  exit 1
}

mkdir -p "$OPENWRT_DIR/files/etc/config" "$OPENWRT_DIR/files/usr/sbin"
install -m 0644 "$CONFIG_SRC" "$OPENWRT_DIR/files/etc/config/dockerd"
install -m 0755 "$PREPARE_SRC" "$OPENWRT_DIR/files/usr/sbin/docker-storage-prepare"

python3 - "$INIT" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
needle = "start_service() {\n"
guard = "\t/usr/sbin/docker-storage-prepare || return 1\n"

if guard.strip() in text:
    print("Docker storage guard already present")
elif needle not in text:
    raise SystemExit("ERROR: dockerd init start_service() anchor not found")
else:
    text = text.replace(needle, needle + guard, 1)
    path.write_text(text)
    print("Inserted ext4 mount guard into dockerd init script")

if guard.strip() not in path.read_text():
    raise SystemExit("ERROR: failed to verify dockerd mount guard")
PY

echo "Docker storage layout configured:"
echo "  Docker data-root: /mnt/sdb/docker"
echo "  containerd root:  /mnt/sdb/docker/containerd (via /var/lib/containerd symlink)"
echo "  Samba share:      /mnt/sdb/samba (kept separate)"
echo "  App data:         /mnt/sdb/appdata"
