#!/bin/sh

failed=0
pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; failed=1; }

[ "$(uci -q get network.lan.ipaddr)" = 192.168.50.1 ] && pass 'LAN address' || fail 'LAN address'
[ "$(uci -q get network.wanpppoe.proto)" = pppoe ] && pass 'PPPoE protocol' || fail 'PPPoE protocol'
[ -n "$(uci -q get network.wanpppoe.username)" ] && pass 'PPPoE username present' || fail 'PPPoE username present'
[ -n "$(uci -q get network.wanpppoe.password)" ] && pass 'PPPoE password present' || fail 'PPPoE password present'

wan_zone=''
for section in $(uci show firewall | sed -n 's/^\(firewall\.[^=]*\)=zone$/\1/p'); do
    [ "$(uci -q get "$section.name")" = wan ] && wan_zone=$section
done
if [ -n "$wan_zone" ] && uci -q get "$wan_zone.network" | grep -qw wanpppoe; then
    pass 'wanpppoe belongs to WAN firewall zone'
else
    fail 'wanpppoe belongs to WAN firewall zone'
fi

wan-mode status
ip -4 route
nslookup www.baidu.com 192.168.50.1 >/dev/null 2>&1 && pass 'LAN DNS' || fail 'LAN DNS'
curl -4 --noproxy '*' -fsS --max-time 10 -o /dev/null http://www.baidu.com/ && pass 'direct HTTP' || fail 'direct HTTP'

if [ -x /etc/init.d/netflow ]; then
    /etc/init.d/netflow status 2>/dev/null | grep -q running && pass 'Netflow running' || fail 'Netflow running'
    nft list tables
fi

exit "$failed"
