#!/usr/bin/env bash
set -euo pipefail

required=(
  luci-app-openclash luci-app-diskman luci-app-ttyd luci-app-samba4
  luci-app-autoreboot luci-app-dockerman
  docker dockerd containerd runc
  iptables-nft iptables-mod-extra ip6tables-nft
  kmod-veth kmod-ipt-nat kmod-ipt-nat6 kmod-ipt-physdev kmod-nf-ipvs
  luci-compat luci-lua-runtime samba4-server ttyd block-mount automount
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

# OpenClash uses LuCI's legacy Lua controller on this LuCI release and the
# firewall4/nftables datapath. Do not require legacy iptables TPROXY/ipset.
if grep -Fqx '# CONFIG_PACKAGE_dnsmasq_full_nftset is not set' .config; then
  echo "ERROR: dnsmasq nftset support is disabled"
  failed=1
elif ! grep -Fqx 'CONFIG_PACKAGE_dnsmasq_full_nftset=y' .config; then
  echo "ERROR: dnsmasq_full_nftset was not selected"
  failed=1
fi

# S20P identity and vendor-specific Wi-Fi / acceleration selections.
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
  CONFIG_PACKAGE_luci-app-mtwifi-cfg=y \
  CONFIG_PACKAGE_luci-app-turboacc-mtk=y; do
  if grep -Fqx "$sym" .config; then
    echo "OK: preserved ${sym}"
  else
    echo "ERROR: required S20P setting missing: ${sym}"
    failed=1
  fi
done

# Docker bridge networking needs kernel network namespaces and veth.
if ! grep -Fqx 'CONFIG_KERNEL_NET_NS=y' .config; then
  echo "ERROR: CONFIG_KERNEL_NET_NS is required for Docker networking"
  failed=1
fi

# Confirm legacy SMB implementation is not selected.
for pkg in luci-app-ksmbd ksmbd-hotplug ksmbd-avahi-service kmod-fs-ksmbd; do
  if grep -Fqx "CONFIG_PACKAGE_${pkg}=y" .config; then
    echo "ERROR: conflicting legacy SMB package selected: ${pkg}"
    failed=1
  fi
done

# Verify Docker's persistent external-storage overlay and fail-closed guard.
if ! grep -Fq "option data_root '/mnt/sdb/docker'" files/etc/config/dockerd; then
  echo "ERROR: Docker data-root overlay is missing or incorrect"
  failed=1
fi
if ! grep -Fq 'docker-storage-prepare' feeds/packages/utils/dockerd/files/dockerd.init; then
  echo "ERROR: dockerd mount guard was not applied"
  failed=1
fi
if ! grep -Fq 'containerd' files/usr/sbin/docker-storage-prepare; then
  echo "ERROR: containerd external storage preparation is missing"
  failed=1
fi

exit "$failed"
