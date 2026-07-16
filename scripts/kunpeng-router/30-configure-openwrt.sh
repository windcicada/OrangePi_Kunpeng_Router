#!/bin/sh
set -eu

# Run from the OpenWrt serial console. The network reload changes the LAN address.
LAN_IP=${LAN_IP:-192.168.50.1}
LAN_NETMASK=${LAN_NETMASK:-255.255.255.0}
LAN_DEVICE=${LAN_DEVICE:-eth0}
WAN_DEVICE=${WAN_DEVICE:-eth1}
PPPOE_MTU=${PPPOE_MTU:-1480}
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die 'run as root'
grep -q 'OpenWrt' /etc/openwrt_release || die 'this script must run inside OpenWrt'

apk update
apk add ppp ppp-mod-pppoe curl ca-bundle luci-ssl luci-compat

# Reuse the existing br-lan device section if the image already has one.
lan_device_section=''
for section in $(uci show network | sed -n 's/^\(network\.[^=]*\)=device$/\1/p'); do
    if [ "$(uci -q get "$section.name")" = br-lan ]; then
        lan_device_section=$section
        break
    fi
done
if [ -z "$lan_device_section" ]; then
    uci set network.lan_bridge=device
    lan_device_section=network.lan_bridge
fi
uci set "$lan_device_section.name=br-lan"
uci set "$lan_device_section.type=bridge"
uci -q delete "$lan_device_section.ports" || true
uci add_list "$lan_device_section.ports=$LAN_DEVICE"

uci set network.lan=interface
uci set network.lan.device=br-lan
uci set network.lan.proto=static
uci set network.lan.ipaddr="$LAN_IP"
uci set network.lan.netmask="$LAN_NETMASK"
uci set network.lan.delegate=0

# Keep both candidates disabled; wan-mode brings up exactly one of them.
uci set network.wan=interface
uci set network.wan.device="$WAN_DEVICE"
uci set network.wan.proto=dhcp
uci set network.wan.auto=0

uci set network.wanpppoe=interface
uci set network.wanpppoe.device="$WAN_DEVICE"
uci set network.wanpppoe.proto=pppoe
uci set network.wanpppoe.auto=0
uci set network.wanpppoe.mtu="$PPPOE_MTU"
uci set network.wanpppoe.defaultroute=1
uci set network.wanpppoe.peerdns=1
uci set network.wanpppoe.ipv6=0

if [ -t 0 ]; then
    printf 'PPPoE username (leave blank to keep the existing value): '
    IFS= read -r pppoe_username
    printf 'PPPoE password (leave blank to keep the existing value): '
    stty -echo
    IFS= read -r pppoe_password
    stty echo
    printf '\n'
    [ -z "$pppoe_username" ] || uci set network.wanpppoe.username="$pppoe_username"
    [ -z "$pppoe_password" ] || uci set network.wanpppoe.password="$pppoe_password"
    unset pppoe_username pppoe_password
fi

uci set dhcp.lan=dhcp
uci set dhcp.lan.interface=lan
uci set dhcp.lan.start=100
uci set dhcp.lan.limit=150
uci set dhcp.lan.leasetime=12h
uci set dhcp.lan.dhcpv4=server
uci set dhcp.lan.dhcpv6=disabled
uci set dhcp.lan.ra=disabled

wan_zone=''
for section in $(uci show firewall | sed -n 's/^\(firewall\.[^=]*\)=zone$/\1/p'); do
    if [ "$(uci -q get "$section.name")" = wan ]; then
        wan_zone=$section
        break
    fi
done
[ -n "$wan_zone" ] || die 'WAN firewall zone was not found'
uci -q del_list "$wan_zone.network=wanpppoe" || true
uci add_list "$wan_zone.network=wanpppoe"
uci set "$wan_zone.input=REJECT"
uci set "$wan_zone.output=ACCEPT"
uci set "$wan_zone.forward=DROP"
uci set "$wan_zone.masq=1"
uci set "$wan_zone.mtu_fix=1"

lan_zone=''
for section in $(uci show firewall | sed -n 's/^\(firewall\.[^=]*\)=zone$/\1/p'); do
    if [ "$(uci -q get "$section.name")" = lan ]; then
        lan_zone=$section
        break
    fi
done
[ -n "$lan_zone" ] || die 'LAN firewall zone was not found'
uci -q delete "$lan_zone.masq" || true
uci -q delete "$lan_zone.masq_src" || true
uci -q delete "$lan_zone.masq_dest" || true

uci commit network
uci commit dhcp
uci commit firewall

[ -f "$SCRIPT_DIR/wan-mode" ] || die 'wan-mode is missing beside this script'
[ -f "$SCRIPT_DIR/wan-mode.init" ] || die 'wan-mode.init is missing beside this script'
[ -f "$SCRIPT_DIR/wanmode.uci" ] || die 'wanmode.uci is missing beside this script'
cp "$SCRIPT_DIR/wan-mode" /usr/sbin/wan-mode
cp "$SCRIPT_DIR/wan-mode.init" /etc/init.d/wan-mode
cp "$SCRIPT_DIR/wanmode.uci" /etc/config/wanmode
chmod 0755 /usr/sbin/wan-mode /etc/init.d/wan-mode
/etc/init.d/wan-mode enable

/etc/init.d/network reload
/etc/init.d/dnsmasq restart
/etc/init.d/firewall restart
/etc/init.d/wan-mode restart

cat <<EOF
Base configuration applied.
LuCI: http://$LAN_IP/
Host rescue address: 192.168.50.2 (configured on the host br-lan)

Check without printing credentials:
  wan-mode status
  test -n "\$(uci -q get network.wanpppoe.username)" && echo username_present=yes
  test -n "\$(uci -q get network.wanpppoe.password)" && echo password_present=yes
EOF
