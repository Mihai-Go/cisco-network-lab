#!/bin/bash
# Reserve a fixed management address per router on libvirt's default network,
# keyed on each VM's MAC address (HQ-R1 .11, BR-R1 .12, ISP1-R .13, ISP2-R .14).
# Run on the KVM host: sudo bash host/dhcp-reserve.sh
i=11
for v in hq-r1 br-r1 isp1-r isp2-r; do
  mac=$(virsh domiflist "$v" | awk '/network/ {print $5; exit}')
  echo "$v $mac 192.168.122.$i"
  virsh net-update default add ip-dhcp-host "<host mac='$mac' name='$v' ip='192.168.122.$i'/>" --live --config
  i=$((i+1))
done
