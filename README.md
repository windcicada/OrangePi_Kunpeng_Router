# Orange Pi Kunpeng Pro OpenWrt/Mihomo 软路由

这套脚本用于把 Orange Pi Kunpeng Pro 配置成双网口软路由：保留厂商 openEuler 作为宿主，在 ARM64 KVM 虚拟机中运行 OpenWrt，由 OpenWrt 负责 PPPoE、NAT、DHCP、DNS 和 Mihomo 规则代理。

> [完整部署教程：Orange Pi Kunpeng Pro 双网口 OpenWrt/Mihomo 软路由部署实录](https://wangyudong.netlify.app/kunpeng-pro-router/)

仓库只保存可以公开的部署脚本和简要说明。完整教程、故障恢复方法和逐步验收记录统一维护在上面的 Blog 页面。

## 网络结构

```mermaid
flowchart LR
    ONT["光猫（桥接）"] --> I226["Intel I226-V\n物理 WAN"]
    I226 --> BWAN["openEuler br-wan"]
    BWAN --> OWAN["OpenWrt VM WAN"]
    OWAN --> OPENWRT["OpenWrt\nPPPoE / NAT / DHCP / DNS / Mihomo"]
    OPENWRT --> OLAN["OpenWrt VM LAN\n192.168.50.1/24"]
    OLAN --> BLAN["openEuler br-lan\n192.168.50.2/24"]
    BLAN --> HNS3["板载 HNS3 LAN"]
    HNS3 --> AP["有线 AP / 交换机"]
```

## 已验证环境

| 组件 | 版本或配置 |
| --- | --- |
| 开发板 | Orange Pi Kunpeng Pro |
| 宿主系统 | openEuler 22.03 LTS-SP4，内核 `5.10.0+` |
| OpenWrt | 25.12.1，`armsr/armv8`，ext4 combined EFI |
| 虚拟化 | KVM/QEMU/libvirt，2 vCPU、1 GiB RAM、4 GiB raw 磁盘 |
| WAN 网卡 | Intel I226-V，PCI ID `8086:125c` |
| LAN 网卡 | Kunpeng Pro 板载 HNS3 |
| 代理 | BoostNet 3.1.4、Mihomo Meta 1.19.28 ARM64 |
| LAN | `192.168.50.0/24`，DHCP `192.168.50.100-249` |

这些版本是已经完成部署和重启验收的组合，不代表脚本可以不经检查地用于其他开发板、内核、网卡或 OpenWrt 版本。

## 脚本执行顺序

| 顺序 | 脚本 | 运行位置 | 用途 |
| --- | --- | --- | --- |
| 1 | `05-flash-emmc.sh` | TF 启动的 openEuler | 将已校验的 openEuler 镜像写入 eMMC |
| 2 | `00-build-igc.sh` | eMMC openEuler | 为当前内核构建并安装 Intel IGC 驱动 |
| 3 | `10-configure-host-bridges.sh` | eMMC openEuler | 准备 `br-wan`、`br-lan` 和物理端口配置 |
| 4 | `20-create-openwrt-vm.sh` | eMMC openEuler | 创建 ARM64 OpenWrt KVM 虚拟机和双桥网络 |
| 5 | `30-configure-openwrt.sh` | OpenWrt | 配置 LAN、DHCP、PPPoE、防火墙和 `wan-mode` |
| 6 | `40-install-boostnet.sh` | OpenWrt | 使用服务商签名公钥安装 BoostNet APK |
| 7 | `90-verify-host.sh` | openEuler | 验收宿主网络、驱动和虚拟机自启动 |
| 8 | `91-verify-openwrt.sh` | OpenWrt | 验收 OpenWrt 网络、防火墙和代理状态 |

`wan-mode`、`wan-mode.init` 和 `wanmode.uci` 共同实现 DHCP/PPPoE 健康检查、自动切换和失败退避。运行任何脚本前，请先阅读[完整教程](https://wangyudong.netlify.app/kunpeng-pro-router/)和 [`scripts/README.md`](scripts/README.md)。

## 安全提醒

- 写入 eMMC 会覆盖目标设备，必须先核对根分区、目标块设备和镜像哈希。
- 创建桥接和切换物理端口可能立即中断 SSH。首次操作必须准备 HDMI、键盘或 `115200 8N1` 串口救援入口。
- 不要把 PPPoE 账号、密码、订阅 URL、BoostNet Token、Mihomo Secret、真实公网地址、物理 MAC、SSH 私钥或设备备份提交到 Git。
- 不要公开 `/etc/config/netflow`、真实 Mihomo 配置或 OpenWrt sysupgrade 备份。
- 不要在 WAN 上直接开放 LuCI、SSH、Mihomo API 或其他管理端口。
- BoostNet APK、签名材料和订阅内容由各自提供方管理，本仓库不重新分发。

脚本包含必要的保护检查，但无法替代部署者对硬件映射、网络拓扑和镜像来源的人工确认。

## License

项目脚本采用 [MIT License](LICENSE)。第三方系统、固件和软件仍受各自许可证约束。
