#!/usr/bin/env bash
set -euo pipefail

IMAGE_GZ=${IMAGE_GZ:-}
IMAGE_SHA256=${IMAGE_SHA256:-}
VM_NAME=${VM_NAME:-openwrt-router}
DISK=${DISK:-/var/lib/libvirt/images/openwrt-router.raw}
DISK_SIZE=${DISK_SIZE:-4G}
RAM_MIB=${RAM_MIB:-1024}
VCPUS=${VCPUS:-2}
EFI_CODE=${EFI_CODE:-/usr/share/edk2/aarch64/QEMU_EFI-pflash.raw}
EFI_VARS=${EFI_VARS:-/usr/share/edk2/aarch64/vars-template-pflash.raw}
NVRAM=${NVRAM:-/var/lib/libvirt/qemu/nvram/${VM_NAME}_VARS.fd}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[[ ${EUID:-$(id -u)} -eq 0 ]] || die 'run as root'
[[ -n "$IMAGE_GZ" && -f "$IMAGE_GZ" ]] || \
  die 'set IMAGE_GZ=/absolute/path/to/openwrt-...generic-ext4-combined-efi.img.gz'
for command in virsh gzip qemu-img parted losetup e2fsck resize2fs; do
  command -v "$command" >/dev/null || die "missing command: $command"
done
[[ -f "$EFI_CODE" && -f "$EFI_VARS" ]] || die 'AArch64 EDK2 firmware is missing'
virsh dominfo "$VM_NAME" >/dev/null 2>&1 && die "domain already exists: $VM_NAME"

if [[ -n "$IMAGE_SHA256" ]]; then
  printf '%s  %s\n' "$IMAGE_SHA256" "$IMAGE_GZ" | sha256sum -c -
fi
gzip -t "$IMAGE_GZ"

install -d -m 0755 "$(dirname "$DISK")"
gzip -dc "$IMAGE_GZ" > "$DISK"
truncate -s "$DISK_SIZE" "$DISK"

loopdev=$(losetup --find --show --partscan "$DISK")
cleanup() { losetup -d "$loopdev" 2>/dev/null || true; }
trap cleanup EXIT

# The armsr combined EFI image uses partition 2 for its ext4 root filesystem.
parted -s "$loopdev" resizepart 2 100%
partprobe "$loopdev" 2>/dev/null || true
sleep 1
e2fsck -fy "${loopdev}p2"
resize2fs "${loopdev}p2"
cleanup
trap - EXIT

for item in 'openwrt-lan br-lan' 'openwrt-wan br-wan'; do
  set -- $item
  network=$1
  bridge=$2
  xml=$(mktemp)
  printf "<network><name>%s</name><forward mode='bridge'/><bridge name='%s'/></network>\n" \
    "$network" "$bridge" > "$xml"
  if ! virsh net-info "$network" >/dev/null 2>&1; then
    virsh net-define "$xml"
  fi
  rm -f "$xml"
  virsh net-autostart "$network"
  virsh net-start "$network" >/dev/null 2>&1 || true
done

install -d -m 0755 "$(dirname "$NVRAM")"
install -m 0644 "$EFI_VARS" "$NVRAM"

domain_xml=$(mktemp)
cat > "$domain_xml" <<EOF
<domain type='kvm'>
  <name>$VM_NAME</name>
  <memory unit='MiB'>$RAM_MIB</memory>
  <currentMemory unit='MiB'>$RAM_MIB</currentMemory>
  <vcpu placement='static'>$VCPUS</vcpu>
  <os>
    <type arch='aarch64' machine='virt'>hvm</type>
    <loader readonly='yes' type='pflash'>$EFI_CODE</loader>
    <nvram template='$EFI_VARS'>$NVRAM</nvram>
    <boot dev='hd'/>
  </os>
  <features><gic version='3'/></features>
  <cpu mode='host-passthrough' check='none'/>
  <clock offset='utc'/>
  <on_poweroff>destroy</on_poweroff>
  <on_reboot>restart</on_reboot>
  <on_crash>restart</on_crash>
  <devices>
    <emulator>/usr/bin/qemu-system-aarch64</emulator>
    <disk type='file' device='disk'>
      <driver name='qemu' type='raw' cache='none' io='native'/>
      <source file='$DISK'/>
      <target dev='vda' bus='virtio'/>
      <address type='pci' domain='0x0000' bus='0x03' slot='0x00' function='0x0'/>
    </disk>
    <controller type='pci' index='0' model='pcie-root'/>
    <controller type='pci' index='1' model='pcie-root-port'>
      <model name='pcie-root-port'/><target chassis='1' port='0x8'/>
      <address type='pci' domain='0x0000' bus='0x00' slot='0x01' function='0x0' multifunction='on'/>
    </controller>
    <controller type='pci' index='2' model='pcie-root-port'>
      <model name='pcie-root-port'/><target chassis='2' port='0x9'/>
      <address type='pci' domain='0x0000' bus='0x00' slot='0x01' function='0x1'/>
    </controller>
    <controller type='pci' index='3' model='pcie-root-port'>
      <model name='pcie-root-port'/><target chassis='3' port='0xa'/>
      <address type='pci' domain='0x0000' bus='0x00' slot='0x01' function='0x2'/>
    </controller>
    <controller type='pci' index='4' model='pcie-root-port'>
      <model name='pcie-root-port'/><target chassis='4' port='0xb'/>
      <address type='pci' domain='0x0000' bus='0x00' slot='0x01' function='0x3'/>
    </controller>
    <controller type='pci' index='5' model='pcie-root-port'>
      <model name='pcie-root-port'/><target chassis='5' port='0xc'/>
      <address type='pci' domain='0x0000' bus='0x00' slot='0x01' function='0x4'/>
    </controller>
    <interface type='network'>
      <mac address='52:54:00:50:00:01'/>
      <source network='openwrt-lan'/><model type='virtio'/>
      <address type='pci' domain='0x0000' bus='0x01' slot='0x00' function='0x0'/>
    </interface>
    <interface type='network'>
      <mac address='52:54:00:50:00:02'/>
      <source network='openwrt-wan'/><model type='virtio'/>
      <address type='pci' domain='0x0000' bus='0x02' slot='0x00' function='0x0'/>
    </interface>
    <serial type='pty'>
      <target type='system-serial' port='0'><model name='pl011'/></target>
    </serial>
    <console type='pty'><target type='serial' port='0'/></console>
    <memballoon model='virtio'>
      <address type='pci' domain='0x0000' bus='0x04' slot='0x00' function='0x0'/>
    </memballoon>
  </devices>
</domain>
EOF

virsh define "$domain_xml"
rm -f "$domain_xml"
virsh start "$VM_NAME"

virsh autostart "$VM_NAME"
virsh domiflist "$VM_NAME"
virsh console "$VM_NAME"
