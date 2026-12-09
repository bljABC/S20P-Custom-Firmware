# CLX S20P 自定义固件（ImmortalWrt 25.12）

目标设备：**CLX S20P / MediaTek MT7986 / `mediatek/filogic` / `clx,s20p`**。

本工程使用 `chasey-dev/immortalwrt-mt798x-rebase` 的 `25.12` 分支，并读取
`Jameslau-tech/ActionsOpenWrtMT798X` 的 S20P 原始配置。编译脚本以原始设备配置为基础，
清理额外 LuCI 插件，但保留 MTK 专有驱动和设备功能配置。

## 集成应用

- OpenClash
- Diskman
- ttyd（含 LuCI 管理界面）
- Samba4（含 LuCI 管理界面；不同时启用 ksmbd）
- Docker Engine（dockerd、Docker CLI、containerd、runc）及 LuCI Docker 管理界面
- 挂载点和常见磁盘文件系统支持

## Docker / Samba4 存储布局

固件预置以下目录规划，Docker 与 Samba4 共用同一个本地 ext4 分区，但数据目录严格分开：

```text
/mnt/sdb/
├── docker/       # Docker 镜像、容器层和 Docker volumes
│   └── containerd/  # containerd 内容与快照数据（/var/lib/containerd 链接至此）
├── samba/        # Samba4 文件共享目录
└── appdata/      # IPTV 等业务容器的持久化配置和数据
```

- Docker daemon 的 `data-root` 固定为 `/mnt/sdb/docker`。
- containerd 的默认数据目录 `/var/lib/containerd` 在首次启动 Docker 时安全地链接到 `/mnt/sdb/docker/containerd`。如果原目录已有数据，脚本会拒绝覆盖，需先人工迁移。
- Samba 共享根目录规划为 `/mnt/sdb/samba`；本固件不会擅自改写 Samba 用户、密码或现有共享配置。
- IPTV 等容器建议把持久化配置映射到 `/mnt/sdb/appdata/<应用名>`，不要放进 Samba 的共享目录。
- SMB 只是文件共享协议；Docker 不会把 SMB 网络路径当作存储后端。这里使用的是路由器本机挂载的 ext4 文件系统。

### Docker 启动保护

固件会给 dockerd 启动流程加一道检查：只有当 `/mnt/sdb` 确实以 **ext4、读写模式**挂载时，才允许 dockerd 启动。磁盘未挂载、挂载成其他文件系统或只读时，服务会失败退出，避免 Docker 把镜像和容器数据写进路由器 overlay 根分区。

首次启用前检查：

```sh
mount | grep ' /mnt/sdb '
df -h /mnt/sdb
ls -ld /mnt/sdb /mnt/sdb/docker /mnt/sdb/samba /mnt/sdb/appdata
```

确认外置盘挂载成功后，再启用并启动 Docker：

```sh
/etc/init.d/dockerd enable
/etc/init.d/dockerd start
docker info
```

如果磁盘没有挂载，先修复 `/etc/config/fstab` / 挂载点设置，不要通过移除启动保护来绕过检查。Docker 服务不会在磁盘检查通过前创建容器数据。

## S20P 关键配置保护

`verify-packages.sh` 在 `make defconfig` 后检查设备 profile、MTK Wi-Fi 驱动、HNAT/WARP、网络命名空间、Docker 依赖以及外置存储配置。任何必需项被 Kconfig 自动取消，工作流都会失败。

## 挂载点与文件系统

挂载功能使用 ImmortalWrt 的 `block-mount`、`automount` 和 LuCI 系统挂载点管理页面，
通常位于 **系统 → 挂载点**。Diskman 另提供磁盘/分区管理功能。

## 编译与刷机

1. 打开仓库的 **Actions**，选择 **Build CLX S20P**。
2. 点击 **Run workflow → Run workflow**，等待任务结束。
3. 只有工作流成功并生成 `S20P-firmware` artifact 后，才下载对应的 sysupgrade 镜像。
4. 刷机前备份配置，并再次确认设备型号为 CLX S20P；不要刷入其他机型固件。

## 重要限制

- 当前路由器的 `/mnt/sdb` 是 ext4，但你此前提供的容量信息显示只剩约 **7.7GB**。这对 Docker 镜像和 IPTV 容器数据偏紧；正式部署前需要规划扩容或安全释放空间，不要直接删除现有视频目录。
- Docker 会增加固件体积、内存和存储开销；S20P 约 2GB RAM，不代表适合同时运行大量容器。
- Docker 默认 bridge 网络依赖 `kmod-veth`。你当前运行中的内核此前测试 `ip link add ... type veth` 返回 `Not supported`，说明现有固件不能直接运行标准 Docker bridge 网络。本项目会在编译阶段检查相关内核配置，但必须以新固件实际编译结果和刷机后的 veth 测试为准。
- Docker 网络与 OpenClash 的透明代理 / TPROXY / bridge netfilter 可能互相影响，需在实机验证，不能只凭编译通过判断兼容。
- 本工程的 Docker 专用固件尚未完成本轮 GitHub Actions 编译，也未在真实 S20P 上验证 Docker bridge/veth、OpenClash、Samba4、无线覆盖、吞吐量、HNAT/WARP 行为。**编译通过不等于实机验证通过。**
