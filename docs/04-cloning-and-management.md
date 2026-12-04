# 04 Cloning and management

Turning one installed router into four, and giving each one a stable management address.

## Template and clones

HQ-R1 is shut down and cloned into a template that is never started. The other routers are cloned from the template, so any of them can be rebuilt in seconds.

```
sudo virt-clone --original hq-r1 --name c8000v-base --file /var/lib/libvirt/images/c8000v-base.qcow2
for r in br-r1 isp1-r isp2-r; do
  sudo virt-clone --original c8000v-base --name $r --file /var/lib/libvirt/images/$r.qcow2
done
sudo virsh list --all
```

`virt-clone` is used instead of copying the disk by hand because Cisco's KVM guide warns that clones made with other tools can fail to boot.

![Cloning the template](images/08-clone-workflow.png)
*The template takes about 45 seconds and each router about 20 seconds. All five VMs are defined and shut off.*

Each VM has a VNC console. With the port set to automatic, the routers can run side by side without clashing:

![VNC ports](images/09-vnc-autoport-check.png)
*`autoport='yes'` on every VM.*

## Management addressing

Gi1 on every router is on libvirt's `default` network (192.168.122.0/24). Clones inherit the source router's configuration, which includes the DHCP client identifier stored on the interface (`ip dhcp client client-id ascii ...` in `show running-config`), which here is the source router's own serial number. Every clone therefore presents the same client ID, libvirt's DHCP server treats them as one client, and the same lease was offered to more than one router. IOS reported the conflict:

![Duplicate address warning](images/10-duplicate-address-console.png)
*`%IP-4-DUPADDR` on the serial console of a freshly cloned router.*

Each router therefore gets a DHCP reservation keyed on its MAC address, so management addresses are stable across reboots and clones (giving each router its own client ID would also work):

| Router | VM name | Management address |
|---|---|---|
| HQ-R1 | `hq-r1` | 192.168.122.11 |
| BR-R1 | `br-r1` | 192.168.122.12 |
| ISP1-R | `isp1-r` | 192.168.122.13 |
| ISP2-R | `isp2-r` | 192.168.122.14 |

The reservations are created by [`host/dhcp-reserve.sh`](../host/dhcp-reserve.sh), which reads each VM's MAC and updates the network in the live and persistent configuration.

![DHCP reservations](images/11-dhcp-reservations.png)
*The script and its output: one reservation per router.*

## Management VRF and base pattern

Gi1 is placed in a management VRF, so the default route learned from libvirt's DHCP never enters the global routing table that the lab itself uses. The same pattern is applied on every router (shown for HQ-R1):

```
hostname HQ-R1
no ip domain lookup
line con 0
 logging synchronous
 exec-timeout 0 0
line vty 0 4
 logging synchronous
 exec-timeout 0 0
vrf definition Mgmt-intf
 address-family ipv4
 exit-address-family
interface Loopback0
 description Router-ID
 ip address 10.20.255.1 255.255.255.255
interface GigabitEthernet1
 description MGMT libvirt default
 vrf forwarding Mgmt-intf
 ip address dhcp
 no shutdown
```

The console timeouts are disabled because this is an isolated lab. The full per-router configurations are in [`configs/`](../configs/).
