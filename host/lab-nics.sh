#!/bin/bash
# Attach the lab NICs to the routers. The VMs must be shut off.
# The order matters: the first NIC attached after the management NIC becomes Gi2.
# Run on the KVM host: sudo bash host/lab-nics.sh
add() { virsh attach-interface "$1" network "lab-$2" --model virtio --config; }
add hq-r1 hq-isp1; add hq-r1 hq-isp2; add hq-r1 hq-lan
add br-r1 br-isp1; add br-r1 br-isp2; add br-r1 br-lan
add isp1-r hq-isp1; add isp1-r br-isp1; add isp1-r isp12
add isp2-r hq-isp2; add isp2-r br-isp2; add isp2-r isp12
