#!/usr/bin/env bash
set -euo pipefail

# Final tested mapping on Kunpeng Pro:
#   WAN_IF=eth0 -> Intel I226-V (igc)
#   LAN_IF=eth1 -> onboard HNS3 platform NIC
WAN_IF=${WAN_IF:-eth0}
LAN_IF=${LAN_IF:-eth1}
LAN_HOST_CIDR=${LAN_HOST_CIDR:-192.168.50.2/24}
BACKUP_DIR=${BACKUP_DIR:-/root/router-network-backup/$(date +%Y%m%d-%H%M%S)}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
has_connection() { nmcli -t -f NAME connection show | grep -Fxq "$1"; }

[[ ${EUID:-$(id -u)} -eq 0 ]] || die 'run as root'
command -v nmcli >/dev/null || die 'NetworkManager/nmcli is required'
[[ -e /sys/class/net/$WAN_IF ]] || die "missing WAN interface: $WAN_IF"
[[ -e /sys/class/net/$LAN_IF ]] || die "missing LAN interface: $LAN_IF"
[[ "$WAN_IF" != "$LAN_IF" ]] || die 'WAN_IF and LAN_IF must differ'

printf 'WAN %s driver=%s mac=%s\n' "$WAN_IF" \
  "$(basename "$(readlink -f "/sys/class/net/$WAN_IF/device/driver")")" \
  "$(cat "/sys/class/net/$WAN_IF/address")"
printf 'LAN %s driver=%s mac=%s\n' "$LAN_IF" \
  "$(basename "$(readlink -f "/sys/class/net/$LAN_IF/device/driver")")" \
  "$(cat "/sys/class/net/$LAN_IF/address")"

mkdir -p "$BACKUP_DIR"
nmcli connection show > "$BACKUP_DIR/connections-before.txt"
cp -a /etc/NetworkManager/system-connections "$BACKUP_DIR/" 2>/dev/null || true

if has_connection br-wan; then
  nmcli connection modify br-wan connection.interface-name br-wan \
    connection.autoconnect yes ipv4.method disabled ipv6.method ignore
else
  nmcli connection add type bridge ifname br-wan con-name br-wan \
    connection.autoconnect yes ipv4.method disabled ipv6.method ignore
fi

if has_connection br-lan; then
  nmcli connection modify br-lan connection.interface-name br-lan \
    connection.autoconnect yes ipv4.method manual \
    ipv4.addresses "$LAN_HOST_CIDR" ipv4.never-default yes ipv6.method ignore
else
  nmcli connection add type bridge ifname br-lan con-name br-lan \
    connection.autoconnect yes ipv4.method manual \
    ipv4.addresses "$LAN_HOST_CIDR" ipv4.never-default yes ipv6.method ignore
fi

if has_connection br-wan-port; then
  nmcli connection modify br-wan-port connection.interface-name "$WAN_IF" \
    connection.master br-wan connection.slave-type bridge connection.autoconnect yes
else
  nmcli connection add type ethernet ifname "$WAN_IF" con-name br-wan-port \
    master br-wan connection.autoconnect yes
fi

if has_connection br-lan-port; then
  nmcli connection modify br-lan-port connection.interface-name "$LAN_IF" \
    connection.master br-lan connection.slave-type bridge connection.autoconnect yes
else
  nmcli connection add type ethernet ifname "$LAN_IF" con-name br-lan-port \
    master br-lan connection.autoconnect yes
fi

cat <<EOF
Profiles prepared and backed up in: $BACKUP_DIR

No live connection has been switched yet. From HDMI/serial console, verify the
physical mapping, disable any old profile that owns $WAN_IF or $LAN_IF, then run:

  nmcli connection up br-lan
  nmcli connection up br-lan-port ifname $LAN_IF
  nmcli connection up br-wan
  nmcli connection up br-wan-port ifname $WAN_IF

Expected host addresses:
  br-wan: no IPv4 address
  br-lan: $LAN_HOST_CIDR
EOF
