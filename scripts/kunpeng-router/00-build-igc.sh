#!/usr/bin/env bash
set -euo pipefail

KREL=${KREL:-$(uname -r)}
KDIR=${KDIR:-/usr/src/kernels/$KREL}
MODULE_DIR="$KDIR/drivers/net/ethernet/intel/igc"
DEST="/lib/modules/$KREL/extra/igc.ko"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[[ ${EUID:-$(id -u)} -eq 0 ]] || die 'run as root'
[[ -d "$KDIR" ]] || die "matching kernel tree not found: $KDIR"
[[ -f "$MODULE_DIR/Makefile" ]] || die 'IGC source is missing'
[[ -f "$KDIR/Module.symvers" ]] || die 'matching Module.symvers is missing'

printf 'Building IGC for running kernel %s\n' "$KREL"
make -C "$KDIR" M=drivers/net/ethernet/intel/igc CONFIG_IGC=m modules

BUILT="$MODULE_DIR/igc.ko"
[[ -f "$BUILT" ]] || die "build did not produce $BUILT"
built_vermagic=$(modinfo -F vermagic "$BUILT")
[[ ${built_vermagic%% *} == "$KREL" ]] || \
  die "vermagic mismatch: $built_vermagic"

if [[ -f "$DEST" ]]; then
  cp -a "$DEST" "$DEST.backup.$(date +%Y%m%d-%H%M%S)"
fi
install -D -m 0644 "$BUILT" "$DEST"
depmod -a "$KREL"
printf 'igc\n' > /etc/modules-load.d/igc.conf

modprobe igc
modinfo -F filename igc
modinfo -F vermagic igc
lspci -nnk | sed -n '/Ethernet controller/,+3p'
ip -br link

cat <<'EOF'
IGC is installed. Confirm the I226-V interface and link with:
  ethtool -i <interface>
  ethtool <interface> | grep -E 'Speed|Link detected'
EOF
