# Kunpeng Pro 软路由脚本

这些脚本与网站上的[完整部署教程](https://wangyudong.netlify.app/kunpeng-pro-router/)
配套。请先确认硬件映射并准备串口或 HDMI 救援入口，再按编号执行：

| 文件 | 运行位置 | 用途 |
| --- | --- | --- |
| `05-flash-emmc.sh` | TF 启动的 openEuler | 把已校验的 openEuler 镜像写入 eMMC |
| `00-build-igc.sh` | eMMC openEuler | 为当前内核构建/安装 Intel IGC |
| `10-configure-host-bridges.sh` | eMMC openEuler | 准备 `br-wan`/`br-lan` 及物理 port 配置 |
| `20-create-openwrt-vm.sh` | eMMC openEuler | 创建 ARM64 OpenWrt KVM VM 和双桥网络 |
| `30-configure-openwrt.sh` | OpenWrt | 配置 LAN、DHCP、PPPoE、防火墙和 `wan-mode` |
| `40-install-boostnet.sh` | OpenWrt | 用服务商签名公钥安装 BoostNet APK |
| `wan-mode` | OpenWrt `/usr/sbin/` | DHCP/PPPoE 健康检查和自动切换 |
| `wan-mode.init` | OpenWrt `/etc/init.d/` | procd 服务定义 |
| `wanmode.uci` | OpenWrt `/etc/config/wanmode` | WAN 选择器默认配置 |
| `90-verify-host.sh` | openEuler | 宿主验收 |
| `91-verify-openwrt.sh` | OpenWrt | OpenWrt 验收，不打印凭据 |

脚本不会包含 PPPoE 凭据、订阅 URL、BoostNet token、物理 MAC 或 SSH 私钥。网络切换
和写盘存在失联/数据破坏风险，必须先阅读教程，并在 HDMI/串口救援可用时执行。

脚本中的默认地址、接口名和版本来自已经验证的部署环境。换用其他开发板、网卡、
内核或 OpenWrt 版本时，必须先逐项核对，不要直接执行。

License: MIT，见仓库根目录 [`LICENSE`](../LICENSE)。
