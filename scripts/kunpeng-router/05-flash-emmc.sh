#!/usr/bin/env bash
set -euo pipefail

# Run only while openEuler is booted from the TF card.
IMAGE=${IMAGE:-}
TARGET=${TARGET:-/dev/mmcblk0}
EXPECTED_ROOT=${EXPECTED_ROOT:-/dev/mmcblk1p1}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[[ ${EUID:-$(id -u)} -eq 0 ]] || die 'run as root'
[[ -n "$IMAGE" ]] || die 'set IMAGE=/absolute/path/to/openEuler.img.xz'
[[ -f "$IMAGE" ]] || die "image not found: $IMAGE"
[[ -b "$TARGET" ]] || die "target is not a block device: $TARGET"

root_source=$(findmnt -no SOURCE /)
[[ "$root_source" == "$EXPECTED_ROOT" ]] || \
  die "root is $root_source, expected TF root $EXPECTED_ROOT"

if findmnt -rn -S "$TARGET" | grep -q . || \
   findmnt -rn -S "${TARGET}p1" | grep -q .; then
  die "$TARGET or ${TARGET}p1 is mounted"
fi

case "$IMAGE" in
  *.xz) xz -t "$IMAGE" ;;
  *.img) : ;;
  *) die 'IMAGE must end in .img or .img.xz' ;;
esac

printf 'Source image: %s\n' "$IMAGE"
printf 'Current root: %s\n' "$root_source"
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS "$TARGET"

if [[ ${I_UNDERSTAND:-NO} != YES ]]; then
  cat >&2 <<'EOF'
Refusing to write without I_UNDERSTAND=YES.
This operation destroys every partition and file on TARGET.
EOF
  exit 2
fi

case "$IMAGE" in
  *.xz)
    xz -dc "$IMAGE" | dd of="$TARGET" bs=16M iflag=fullblock \
      oflag=direct status=progress conv=fsync
    ;;
  *.img)
    dd if="$IMAGE" of="$TARGET" bs=16M iflag=fullblock \
      oflag=direct status=progress conv=fsync
    ;;
esac

sync
blockdev --rereadpt "$TARGET" || true
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,UUID "$TARGET"

cat <<'EOF'
Write complete. Power off normally, remove the TF card, select eMMC boot,
then verify that findmnt -no SOURCE / reports /dev/mmcblk0p1.
EOF
