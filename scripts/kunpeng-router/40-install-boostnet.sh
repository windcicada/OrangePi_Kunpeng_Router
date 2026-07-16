#!/bin/sh
set -eu

PLUGIN_APK=${PLUGIN_APK:-}
SIGNING_KEY=${SIGNING_KEY:-}
PLUGIN_SHA256=${PLUGIN_SHA256:-}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
[ "$(id -u)" -eq 0 ] || die 'run as root'
[ -n "$PLUGIN_APK" ] && [ -f "$PLUGIN_APK" ] || \
    die 'set PLUGIN_APK=/absolute/path/to/luci-app-BoostNet_*.apk'
[ -n "$SIGNING_KEY" ] && [ -f "$SIGNING_KEY" ] || \
    die 'set SIGNING_KEY=/absolute/path/to/vendor-signing.rsa.pub'

if [ -n "$PLUGIN_SHA256" ]; then
    printf '%s  %s\n' "$PLUGIN_SHA256" "$PLUGIN_APK" | sha256sum -c -
fi

apk update
apk add curl luci-base luci-compat ca-bundle
cp "$SIGNING_KEY" "/etc/apk/keys/$(basename "$SIGNING_KEY")"
chmod 0644 "/etc/apk/keys/$(basename "$SIGNING_KEY")"

# The vendor key is installed above; do not bypass signature checks.
apk add "$PLUGIN_APK"

/etc/init.d/rpcd restart
/etc/init.d/uhttpd restart
/etc/init.d/netflow enable 2>/dev/null || true

cat <<'EOF'
BoostNet is installed. Complete subscription/account setup in LuCI.
Recommended first settings:
  proxy mode: rule
  run mode: redir-host
  LAN proxy: enabled
  IPv6 proxy: disabled until leak tests pass
  DNS/dnsmasq integration: enabled

Never publish /etc/config/netflow or a Mihomo config generated from a real
subscription; both may contain credentials, tokens, server names, or API keys.
EOF
