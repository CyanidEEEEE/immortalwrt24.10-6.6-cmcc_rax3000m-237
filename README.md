# CMCC RAX3000M ImmortalWrt 25.12 (Linux 6.12) 闭源驱动轻 NAS 固件

基于 [`chasey-dev/immortalwrt-mt798x-rebase`](https://github.com/chasey-dev/immortalwrt-mt798x-rebase) `25.12` 分支（Linux 6.12 + MTK 闭源无线驱动 + WED v2 / HNAT 硬件加速）自动云编译。

## 固件信息

- **分支**：`openwrt-25.12`（保留 `openwrt-24.10-6.6` 旧分支可随时回滚）
- **目标设备**：CMCC RAX3000M（128M NAND，主线 U-Bootmod FIT 布局，产物为 `sysupgrade.itb`）
- **管理后台**：`192.168.212.1` | 账号：`root` | 密码：无 | 主题：`Argon`
- **包管理器**：`apk`（OpenWrt / ImmortalWrt 25.12 原生切换，已取代 `opkg`）

## 集成插件与文件系统

- **代理**：`luci-app-passwall2`（仅集成 `xray-core` + `nftables` 透明代理，已剔除 `sing-box` 与 `iptables` 冗余）
- **轻 NAS 服务**：`luci-app-ksmbd` + `wsdd2`、`luci-app-vsftpd`（不含 `openssh-sftp-server`）、原生 `luci-app-openlist`
- **磁盘与功耗**：`luci-app-diskman`、`luci-app-hd-idle`、`zram-swap`
- **文件系统与 USB**：`kmod-fs-btrfs` + `btrfs-progs`、`kmod-fs-ext4` + `e2fsprogs`、`kmod-fs-ntfs3` + `ntfs3-mount` + `ntfs-3g-utils` + `kmod-nls-utf8`、`kmod-fs-exfat`、`kmod-fs-vfat`、`kmod-usb-storage` + `kmod-usb-storage-uas` + `kmod-usb3`
- **常用工具**：`luci-app-ttyd`、`luci-app-lucky`、`luci-app-zerotier`

## 固化本地化定制（`diy-part2.sh`）

- **默认关闭 `firewall.fullcone`**：将 `firewall4` 默认 `option fullcone` 置为 `0`（仍保留 `kmod-nft-fullcone` 模块，需要时可在 LuCI 按需开启），避免默认搭配 Linux 6.12 + MTK HNAT 触发死锁。
- **原生 OpenList 支持 FTP / SFTP**：修补 `openlist.init`，读取 UCI `ftp_*` / `sftp_*` 选项并持久化生成 `:5221`（FTP）与 `:5222`（SFTP）配置，保留配置升级后不失效。
- **MTK 无线 Group Rekey 可关闭**：修补 `mtwifi-cfg-ucode/converter.uc`，支持 `wpa_group_rekey='0'` 自动生成 `RekeyMethod=DISABLE`。
- **MT7981 双核 RPS 与 `pppoe-wan` 负载均衡**：修补 `mtk-smp/files/smp.sh`，在 `MT7981_whnat()` 中将 `$ethif1 $ethif2` 加入 `CPU1_RPS` 并对 `pppoe-wan` 启用双核 RPS（`3`），消除单核 CPU0 软中断丢包。
- **网络队列与 RPS 流表调优**：预置 `/etc/sysctl.d/99-netdev-tuning.conf`，将 `net.core.netdev_max_backlog` 与 `net.core.rps_sock_flow_entries` 提升至 `4096`。
- **修复 `fw4` 软件 Flow Offload 桥接端口展开**：新增 `firewall4` 补丁 `900-fw4-sw-offload-resolve-lower-devices.patch`，在关闭 `mtkhnat`、仅开启软件 `flow_offloading='1'` 时同样展开 `br-lan` 下挂物理/无线端口（`lan1-3`、`ra0`、`rax0`），确保 MTK 6.12 内核下 `[OFFLOAD]` 正常命中。

## 使用与刷机注意事项

1. **禁止保留配置升级**：从 24.10（`opkg` / 6.6）跨大版本刷入 25.12（`apk` / 6.12）时，请务必取消勾选“保留配置”，刷机后清理浏览器缓存。
2. **OpenList 路径设置**：首次启动后请在 OpenList 配置中将数据目录与临时缓存目录指到外挂硬盘，避免写入 128M NAND overlay。
3. **硬件加速互斥**：固件默认启用 MTK HNAT + WED 硬件加速，请勿在防火墙或 TurboACC 中额外开启软件/硬件 Flow Offloading，否则可能引发冲突重启。
4. **定时更新检查**：如需每日自动检测上游更新生效，请在 GitHub 仓库 `Settings → General → Default branch` 将默认分支切换为 `openwrt-25.12`。
