#!/usr/bin/env bash
set -uo pipefail

WAN_IF=${WAN_IF:-eth0}
LAN_IF=${LAN_IF:-eth1}
VM_NAME=${VM_NAME:-openwrt-router}
failed=0

check() {
  description=$1
  shift
  if "$@"; then printf 'PASS  %s\n' "$description"; else printf 'FAIL  %s\n' "$description"; failed=1; fi
}

check 'NetworkManager active' systemctl is-active --quiet NetworkManager
check 'libvirtd active' systemctl is-active --quiet libvirtd
check 'OpenWrt VM running' test "$(virsh domstate "$VM_NAME" 2>/dev/null | tr -d '\r')" = running
check 'OpenWrt VM autostart' sh -c "virsh dominfo '$VM_NAME' | grep -Eq 'Autostart:.*(enable|启用|yes)'"
check 'IGC module loaded' sh -c 'lsmod | grep -q "^igc "'
check 'WAN enslaved to br-wan' test "$(basename "$(readlink -f "/sys/class/net/$WAN_IF/master" 2>/dev/null)")" = br-wan
check 'LAN enslaved to br-lan' test "$(basename "$(readlink -f "/sys/class/net/$LAN_IF/master" 2>/dev/null)")" = br-lan
check 'br-wan has no host IPv4' sh -c '! ip -4 -o addr show dev br-wan | grep -q .'
check 'br-lan rescue IP present' sh -c 'ip -4 -o addr show dev br-lan | grep -q "192.168.50.2/24"'

printf '\nInterfaces:\n'
ip -br link show "$WAN_IF"
ip -br link show "$LAN_IF"
ip -br addr show br-wan
ip -br addr show br-lan
virsh domiflist "$VM_NAME"
exit "$failed"
