# CLX S20P 自定义固件（ImmortalWrt 25.12）

目标设备：**CLX S20P / MediaTek MT7986 / `mediatek/filogic` / `clx,s20p`**。

本工程使用 `chasey-dev/immortalwrt-mt798x-rebase` 的 `25.12` 分支，并读取
`Jameslau-tech/ActionsOpenWrtMT798X` 的 S20P 原始配置。编译脚本以原始设备配置为基础，
清理额外 LuCI 插件，但保留 MTK 专有驱动和设备功能配置。

## 应集成的应用

- OpenClash
- Diskman
- AutoReboot（LuCI 定时自动重启管理）
- ttyd（含 LuCI 管理界面）
- Samba4（含 LuCI 管理界面；不同时启用 ksmbd）
- 挂载点和常见磁盘文件系统支持

此外保留设备维护所需的基础管理界面：防火墙、MTK Wi-Fi 配置、MTK TurboACC 管理。
这些是设备/系统管理功能，不属于额外安装的第三方应用。

## S20P 关键配置保护

`verify-packages.sh` 在 `make defconfig` 后检查以下项目仍然启用：

- `clx_s20p` 设备 profile
- `kmod-mt_wifi` 和 `CONFIG_MTK_MT_WIFI_DRIVER_VERSION_7673`（MTK Wi-Fi 7.6.7.3）
- `kmod-mediatek_hnat`
- `kmod-warp` 和 `CONFIG_MTK_WARP_V2`
- MTK Wi-Fi 与 TurboACC 管理界面

如果这些项目被 Kconfig 自动取消，工作流会失败，不会把该配置标记为成功。

## 挂载点说明

挂载功能使用 OpenWrt/ImmortalWrt 的 `block-mount`、`automount` 和 LuCI 系统挂载点管理页面，
通常位于 **系统 → 挂载点**。Diskman 另提供磁盘/分区管理功能。
本工程不假定一定存在独立的 `luci-app-mount` 包；不会因该包不存在而伪造安装成功。

## Docker 支持

固件集成 Docker Engine、containerd、runc 和 LuCI Dockerman，并启用 Docker bridge 网络所需的
network namespace、veth 与 NAT 内核模块。

Docker 数据目录固定为 `/mnt/sdb/docker`。首次启动 Docker 前，启动保护脚本会检查
`/mnt/sdb` 是否以可写 ext4 挂载；未挂载、只读或文件系统类型不符时拒绝启动，避免 Docker
数据意外写入路由器 overlay。请先在 **系统 → 挂载点** 将目标磁盘配置为 ext4 并确保开机自动挂载。
`/mnt/sdb` 还会保留独立的 `samba` 和 `appdata` 目录。若设备已有非空
`/var/lib/containerd`，脚本会停止并要求手动迁移，不会覆盖现有数据。

Docker bridge/veth、OpenClash 透明代理、防火墙规则及 Samba 共存仍需在真实 S20P 上验证；
Actions 编译成功不代表容器网络已通过实机测试。

## 定时重启

预装的 `luci-app-autoreboot` 默认配置为**每周一 23:55 重启整台路由器**，并在首次启动时启用
对应服务。可在 LuCI **系统 → 定时重启** 页面修改或删除计划。设备需要保持正确的系统时间和
时区；定时任务由系统 cron 执行。

## 如何上传并编译

1. 解压本工程 ZIP。
2. 打开自己的 GitHub 仓库，选择 **Add file → Upload files**。
3. 上传解压后目录中的全部内容，注意 `.github/workflows/build-s20p.yml` 必须保留在这个准确路径。
4. 点击 **Commit changes**。
5. 打开仓库的 **Actions**，选择 **Build CLX S20P**。
6. 点击 **Run workflow → Run workflow**。
7. 等待工作流完成。成功后打开该次运行页面，在 **Artifacts** 下载 `S20P-firmware`。

如果 GitHub 网页上传时没有显示 `.github` 目录，不能只上传 README 和 scripts；必须确保 workflow 文件实际进入 `.github/workflows/`，否则 Actions 中不会出现本工程的编译任务。

## 重要注意事项

- 首次构建需要从上游下载完整源码和依赖，耗时较长；GitHub Actions 可能因资源、上游变化或包依赖问题失败。
- OpenClash 集成 LuCI 应用及其构建依赖，不包含你的订阅、节点或个性化规则；首次启动后自行配置。
- Samba4 首次启动后仍需配置共享目录、账户和权限。不要把 SMB 或 ttyd 直接暴露到公网。
- ttyd 是 Web 终端，只建议在可信 LAN 中使用。
- 刷机前确认设备确实是 CLX S20P，备份现有配置。不要刷入其他机型固件。
- Run #35 的基线固件已通过 GitHub Actions 编译；本分支新增 Docker 与定时重启后的构建结果需以本分支 Actions 为准。尚未在真实 S20P 上验证 Docker bridge/veth、OpenClash 透明代理共存、冷启动和无线吞吐量。**编译通过不等于实机验证通过。**
