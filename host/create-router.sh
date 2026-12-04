#!/bin/bash
# Install the first C8000V from the ISO onto a blank 8 GiB disk (see docs/03-first-router.md).
# Usage: sudo bash host/create-router.sh /path/to/c8000v-universalk9_vga.17.12.08.iso
ISO="$1"
NAME=hq-r1
qemu-img create -f qcow2 /var/lib/libvirt/images/$NAME.qcow2 8G
virt-install \
  --name $NAME \
  --memory 4096 --vcpus 2 --cpu host-passthrough \
  --os-variant generic \
  --disk path=/var/lib/libvirt/images/$NAME.qcow2,format=qcow2,bus=virtio \
  --cdrom "$ISO" \
  --network network=default,model=virtio \
  --graphics vnc,listen=127.0.0.1,port=5901 \
  --console pty,target_type=serial \
  --noautoconsole
