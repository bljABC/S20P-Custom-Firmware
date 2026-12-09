#!/usr/bin/env bash
set -euo pipefail

required=(
  luci-app-openclash luci-app-diskman luci-app-ttyd luci-app-samba4
  luci-compat luci-lua-runtime samba4-server ttyd block-mount automount
  docker dockerd containerd runc luci-app-dockerman
  iptables-nft iptables-mod-extra ip6tables-nft
  kmod-veth kmod-ipt-nat kmod-ipt-nat6 kmod-ipt-physdev kmod-nf-ipvs
  kmod-fs-ext4 kmod-fs-vfat kmod-fs-exfat ca-bundle ip-full
  kmod-inet-diag kmod-tun kmod-nft-tproxy dnsmasq-full
)
failed=0
for pkg in "${required[@]}"; do
  if grep -Fqx "CONFIG_PACKAGE_${pkg}=y" .config; then
    echo "OK: ${pkg}"
  else
    echo "ERROR: ${pkg} missing after make defconfig"
    failed=1
  fi
done

if grep -Fqx '# CONFIG_PACKAGE_dnsmasq_full_nftset is not set' .config; then
  echo "ERROR: dnsmasq nftset support is disabled"
  failed=1
elif ! grep -Fqx 'CONFIG_PACKAGE_dnsmasq_full_nftset=y' .config; then
  echo "ERROR: dnsmasq_full_nftset was not selected"
  failed=1
fi

for sym in \
  CONFIG_TARGET_mediatek=y \
  CONFIG_TARGET_mediatek_filogic=y \
  CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_clx_s20p=y \
  CONFIG_PACKAGE_kmod-mt_wifi=y \
  CONFIG_PACKAGE_kmod-mediatek_hnat=y \
  CONFIG_PACKAGE_kmod-warp=y \
  CONFIG_MTK_CHIP_MT7986=y \
  CONFIG_MTK_MT_WIFI_DRIVER_VERSION_7673=y \
  CONFIG_MTK_WARP_V2=y \
  CONFIG_KERNEL_NET_NS=y \
  CONFIG_PACKAGE_luci-app-mtwifi-cfg=y \
  CONFIG_PACKAGE_luci-app-turboacc-mtk=y; do
  if grep -Fqx "$sym" .config; then
    echo "OK: preserved ${sym}"
  else
    echo "ERROR: required S20P setting missing: ${sym}"
    failed=1
  fi
done

if ! grep -Fqx 'CONFIG_PACKAGE_kmod-veth=y' .config; then
  echo 'ERROR: Docker bridge networking requires kmod-veth; it is not enabled'
  failed=1
fi

for pkg in luci-app-ksmbd ksmbd-hotplug ksmbd-avahi-service kmod-fs-ksmbd; do
  if grep -Fqx "CONFIG_PACKAGE_${pkg}=y" .config; then
    echo "ERROR: conflicting legacy SMB package selected: ${pkg}"
    failed=1
  fi
done

# Ensure the firmware overlay configures Docker storage on the local ext4 disk
# and that dockerd is guarded against starting without that disk mounted.
if ! grep -Fq "option data_root '/mnt/sdb/docker'" files/etc/config/dockerd; then
  echo 'ERROR: Docker data-root overlay is missing or incorrect'
  failed=1
fi
if ! grep -Fq 'docker-storage-prepare' feeds/packages/utils/dockerd/files/dockerd.init; then
  echo 'ERROR: dockerd mount guard was not applied'
  failed=1
fi
if ! grep -Fq 'containerd' files/usr/sbin/docker-storage-prepare; then
  echo 'ERROR: containerd external storage preparation is missing'
  failed=1
fi

exit "$failed"
