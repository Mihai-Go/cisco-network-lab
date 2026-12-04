# 05 Links and NICs

The routers are connected with isolated Linux bridges that act as cables. This page covers how they are created, how NIC order maps to interface names, and how the result was verified.

## Link plan

| Link | libvirt network | Subnet | End A | End B |
|---|---|---|---|---|
| HQ to ISP1 | `lab-hq-isp1` | 10.20.100.0/30 | HQ-R1 Gi2 (.1) | ISP1-R Gi2 (.2) |
| HQ to ISP2 | `lab-hq-isp2` | 10.20.100.4/30 | HQ-R1 Gi3 (.5) | ISP2-R Gi2 (.6) |
| Branch to ISP1 | `lab-br-isp1` | 10.20.100.8/30 | BR-R1 Gi2 (.9) | ISP1-R Gi3 (.10) |
| Branch to ISP2 | `lab-br-isp2` | 10.20.100.12/30 | BR-R1 Gi3 (.13) | ISP2-R Gi3 (.14) |
| ISP1 to ISP2 | `lab-isp12` | 10.20.100.16/30 | ISP1-R Gi4 (.17) | ISP2-R Gi4 (.18) |
| HQ LAN | `lab-hq-lan` | 10.20.20.0/24 | HQ-R1 Gi4 (.1) | CUCM and CUBE later |
| Branch LAN | `lab-br-lan` | 10.20.50.0/24 | BR-R1 Gi4 (.1) | |

Gi1 on every router is the management interface (see [04](04-cloning-and-management.md)).

## Bridges

Each link is a libvirt network that is only a bridge: no forwarding, no DHCP and no IP address on the host. Spanning tree is off because each link has exactly two ports. The seven networks are created by [`host/lab-nets.sh`](../host/lab-nets.sh):

```
<network>
  <name>lab-hq-isp1</name>
  <bridge name='br-hq-isp1' stp='off' delay='0'/>
</network>
```

![Lab networks](images/12-lab-networks.png)
*The seven networks defined, started and autostarted, listed next to `default`.*

## NIC order

IOS XE numbers its interfaces in the order the virtual NICs are presented to the guest, so the order in which NICs are attached decides which interface is Gi2, Gi3 and Gi4. [`host/lab-nics.sh`](../host/lab-nics.sh) attaches them in link-plan order while the VMs are shut off:

```
add() { virsh attach-interface "$1" network "lab-$2" --model virtio --config; }
add hq-r1 hq-isp1; add hq-r1 hq-isp2; add hq-r1 hq-lan
```

![NIC attach script](images/13-nic-attach-script.png)
*The script and the confirmations from libvirt.*

## Verification

The mapping is verified from both sides. The host side lists each NIC with its network and MAC address:

![HQ-R1 NICs on the host](images/14-hq-r1-domiflist.png)
*`virsh domiflist hq-r1`: the default network first, then the three lab networks in plan order.*

The router side reports the hardware address of each interface. They match the host's MACs: Gi2 is `5254.00c9.7834` (`lab-hq-isp1`), Gi3 is `5254.0005.5ce9` (`lab-hq-isp2`) and Gi4 is `5254.0011.012a` (`lab-hq-lan`).

![HQ-R1 interface MACs](images/15-hq-r1-nic-mac-check.png)
*`show interfaces ... | include bia` on HQ-R1.*

All four routers with their link addresses and loopbacks:

![Interface summary of all routers](images/16-router-interfaces.png)
*`show ip interface brief` on HQ-R1, BR-R1, ISP1-R and ISP2-R (top to bottom): every interface up/up.*

Each link is tested from one end to the other:

```
for t in "11 10.20.100.2" "11 10.20.100.6" "12 10.20.100.10" "12 10.20.100.14" "13 10.20.100.18"; do
  set -- $t; echo "== from .$1 to $2"; ssh labadmin@192.168.122.$1 "ping $2"; done
```

![Link tests](images/17-link-tests.png)
*All five links answer 5 of 5. On a freshly booted link the first probe can be lost while ARP resolves.*
