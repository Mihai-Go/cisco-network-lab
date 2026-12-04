#!/bin/bash
# Create the seven isolated bridge networks that act as cables between the routers.
# Each network is a bridge with no host IP, no forwarding and no DHCP.
# Run on the KVM host: sudo bash host/lab-nets.sh
for n in hq-isp1 hq-isp2 br-isp1 br-isp2 isp12 hq-lan br-lan; do
  cat > /tmp/lab-$n.xml <<XML
<network>
  <name>lab-$n</name>
  <bridge name='br-$n' stp='off' delay='0'/>
</network>
XML
  virsh net-define /tmp/lab-$n.xml
  virsh net-autostart lab-$n
  virsh net-start lab-$n
done
