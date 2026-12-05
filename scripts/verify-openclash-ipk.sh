#!/usr/bin/env bash
set -euo pipefail

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
root="$tmp/root"
mkdir -p "$root"

# ImmortalWrt/OpenWrt 25.12 uses APK v3 (ADB container), not legacy IPK.
# Keep IPK support for older branches so this check remains reusable.
apk_file="$(find bin/packages -type f -name 'luci-app-openclash-*.apk' -print -quit)"
ipk_file="$(find bin/packages -type f -name 'luci-app-openclash_*.ipk' -print -quit)"

if [[ -n "$apk_file" ]]; then
  package_file="$(realpath "$apk_file")"
  magic="$(od -An -tc -N3 "$package_file" | tr -d ' \n')"
  if [[ "$magic" != "ADB" ]]; then
    echo "ERROR: OpenClash .apk is not an APK v3 ADB container (magic: $magic)"
    exit 1
  fi

  apk_tool=""
  if [[ -x "$PWD/staging_dir/host/bin/apk" ]]; then
    apk_tool="$PWD/staging_dir/host/bin/apk"
  elif command -v apk >/dev/null 2>&1; then
    apk_tool="$(command -v apk)"
  else
    apk_tool="$(find staging_dir/host -type f -name apk -perm -111 -print -quit 2>/dev/null || true)"
  fi

  if [[ -z "$apk_tool" || ! -x "$apk_tool" ]]; then
    echo "ERROR: APKv3 package found, but the host apk-tools executable is missing"
    echo "Searched staging_dir/host/bin/apk and PATH"
    exit 1
  fi

  echo "Checking APKv3 package: $package_file"
  "$apk_tool" extract --allow-untrusted --no-chown --destination "$root" "$package_file"
elif [[ -n "$ipk_file" ]]; then
  package_file="$(realpath "$ipk_file")"
  echo "Checking legacy IPK package: $package_file"
  mkdir -p "$tmp/ipk"
  (
    cd "$tmp/ipk"
    ar x "$package_file"
  )
  data_archive="$(find "$tmp/ipk" -maxdepth 1 -type f -name 'data.tar.*' -print -quit)"
  if [[ -z "$data_archive" ]]; then
    echo "ERROR: OpenClash IPK has no data archive"
    exit 1
  fi
  case "$data_archive" in
    *.tar.zst) tar --zstd -xf "$data_archive" -C "$root" ;;
    *.tar.xz)  tar -xJf "$data_archive" -C "$root" ;;
    *.tar.gz)  tar -xzf "$data_archive" -C "$root" ;;
    *.tar)     tar -xf "$data_archive" -C "$root" ;;
    *) echo "ERROR: unsupported IPK data archive: $data_archive"; exit 1 ;;
  esac
else
  echo "ERROR: luci-app-openclash package was not produced"
  echo "Searched for APKv3 luci-app-openclash-*.apk and legacy luci-app-openclash_*.ipk under bin/packages"
  find bin/packages -maxdepth 5 -type f \( -name '*openclash*' -o -name '*.apk' \) -print 2>/dev/null | head -100 || true
  exit 1
fi

required=(
  etc/config/openclash
  etc/init.d/openclash
  usr/lib/lua/luci/controller/openclash.lua
  usr/share/rpcd/acl.d/luci-app-openclash.json
  usr/share/openclash/openclash.sh
)
for path in "${required[@]}"; do
  if [[ -f "$root/$path" ]]; then
    echo "OK: OpenClash payload contains $path"
  else
    echo "ERROR: OpenClash payload is missing $path"
    exit 1
  fi
done

echo "OpenClash package payload validation passed"
