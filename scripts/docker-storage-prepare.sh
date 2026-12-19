#!/bin/sh
set -eu

MOUNTPOINT="/mnt/sdb"
DOCKER_ROOT="$MOUNTPOINT/docker"
CONTAINERD_ROOT="$DOCKER_ROOT/containerd"
CONTAINERD_LINK="/var/lib/containerd"

# Fail closed: never let Docker silently fall back to router overlay storage.
awk -v mp="$MOUNTPOINT" '
  $2 == mp && $3 == "ext4" {
    n = split($4, opts, ",")
    for (i = 1; i <= n; i++) if (opts[i] == "rw") rw = 1
    found = 1
  }
  END { exit !(found && rw) }
' /proc/mounts || {
  logger -t docker-storage -p err \
    "Refusing to start Docker: $MOUNTPOINT is not mounted read-write as ext4"
  echo "ERROR: $MOUNTPOINT must be mounted read-write as ext4 before Docker starts" >&2
  exit 1
}

mkdir -p "$DOCKER_ROOT" "$MOUNTPOINT/samba" "$MOUNTPOINT/appdata" "$CONTAINERD_ROOT"
[ -w "$DOCKER_ROOT" ] || {
  echo "ERROR: Docker data directory is not writable: $DOCKER_ROOT" >&2
  exit 1
}

# containerd keeps its own content/snapshot store outside Docker's data-root.
# Put that store on the same local disk without deleting or migrating existing data.
if [ -L "$CONTAINERD_LINK" ]; then
  [ "$(readlink "$CONTAINERD_LINK")" = "$CONTAINERD_ROOT" ] || {
    echo "ERROR: $CONTAINERD_LINK points somewhere unexpected; refusing to change it" >&2
    exit 1
  }
elif [ -e "$CONTAINERD_LINK" ]; then
  [ -d "$CONTAINERD_LINK" ] && [ -z "$(ls -A "$CONTAINERD_LINK")" ] || {
    echo "ERROR: $CONTAINERD_LINK already contains data; manual migration is required" >&2
    exit 1
  }
  rmdir "$CONTAINERD_LINK"
  ln -s "$CONTAINERD_ROOT" "$CONTAINERD_LINK"
else
  mkdir -p "$(dirname "$CONTAINERD_LINK")"
  ln -s "$CONTAINERD_ROOT" "$CONTAINERD_LINK"
fi

echo "Docker storage ready on $MOUNTPOINT"
