#!/usr/bin/env bash
set -euo pipefail

ipk="$(find bin/packages -type f -name 'luci-app-openclash_*.ipk' -print -quit)"
if [[ -z "$ipk" ]]; then
  echo "ERROR: luci-app-openclash IPK was not produced"
  exit 1
fi
ipk="$(realpath "$ipk")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

(
  cd "$tmp"
  ar x "$ipk"
)
data_archive="$(find "$tmp" -maxdepth 1 -type f -name 'data.tar.*' -print -quit)"
if [[ -z "$data_archive" ]]; then
  echo "ERROR: OpenClash IPK has no data archive"
  exit 1
fi

case "$data_archive" in
  *.tar.zst) tar --zstd -tf "$data_archive" ;;
  *.tar.xz)  tar -tJf "$data_archive" ;;
  *.tar.gz)  tar -tzf "$data_archive" ;;
  *.tar)     tar -tf "$data_archive" ;;
  *) echo "ERROR: unsupported IPK data archive: $data_archive"; exit 1 ;;
esac | sed 's#^\./##' > "$tmp/files"

required=(
  etc/config/openclash
  etc/init.d/openclash
  usr/lib/lua/luci/controller/openclash.lua
  usr/share/rpcd/acl.d/luci-app-openclash.json
  usr/share/openclash/openclash.sh
)
for path in "${required[@]}"; do
  if grep -Fqx "$path" "$tmp/files"; then
    echo "OK: OpenClash payload contains $path"
  else
    echo "ERROR: OpenClash payload is missing $path"
    exit 1
  fi
done
