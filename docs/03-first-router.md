# 03 First router

Installing Cisco Catalyst 8000V on KVM, switching it to a serial console, and checking its licensing state. HQ-R1 is built first and becomes the template for the other routers (see [04](04-cloning-and-management.md)).

## What the image package contains

| File | Size | Role |
|---|---|---|
| `c8000v-universalk9_vga.17.12.08.iso` | 940 MB | The IOS XE installer |
| `c8000v_harddisk_8G.vmdk`, `c8000v_harddisk_16G.vmdk` | 0.7 MiB and 1.3 MiB | Empty virtual disks (8 and 16 GiB) |
| `c8000v-universalk9.17.12.08.ova` and the `.ovf` | | VMware packaging |

The VMDKs are only a few hundred kilobytes for an 8 GiB or 16 GiB virtual size, so they are blank disks. The software comes from the ISO. This agrees with Cisco's KVM installation guide: the OVA template is not supported on KVM, installation from the ISO needs a virtual CD drive, the minimum disk is 8 GiB and virtio network cards are supported. The OVF bootstrap properties (hostname, SSH, credentials) are specific to VMware vCenter, so the router is configured from its console.

## Install

A blank 8 GiB disk and the ISO as a CD drive:

```
sudo qemu-img create -f qcow2 /var/lib/libvirt/images/hq-r1.qcow2 8G

sudo virt-install \
  --name hq-r1 \
  --memory 4096 --vcpus 2 --cpu host-passthrough \
  --os-variant generic \
  --disk path=/var/lib/libvirt/images/hq-r1.qcow2,format=qcow2,bus=virtio \
  --cdrom /var/lib/libvirt/images/staging/Cisco/C8000V/c8000v/c8000v-universalk9_vga.17.12.08.iso \
  --network network=default,model=virtio \
  --graphics vnc,listen=127.0.0.1,port=5901 \
  --console pty,target_type=serial \
  --noautoconsole
```

The same commands are in [`host/create-router.sh`](../host/create-router.sh). The ISO is the VGA build, so the installer is watched over VNC. VNC listens on localhost only and is reached through an SSH tunnel:

```
ssh -i <key>.pem -L 5901:127.0.0.1:5901 rocky@<host>
# then connect a VNC client (for example TigerVNC) to localhost::5901
```

The installer writes IOS XE to the disk (the qcow2 grows to about 2 GiB) and powers the VM off. The ISO is then ejected so the disk is the only boot device:

```
sudo virsh domblklist hq-r1
sudo virsh change-media hq-r1 hda --eject --config
sudo virsh start hq-r1
```

At the GRUB menu the default entry is the installed system (`packages.conf`). The second entry is the golden image kept for recovery.

![GRUB menu](images/05-c8000v-grub-menu.png)
*GRUB on first boot: `packages.conf` is the normal boot, the golden image is for recovery.*

## Base configuration

The initial configuration dialog is skipped (option 0, return to the IOS prompt without saving) and the router is configured from the CLI. The base is a hostname, a local administrator, SSH version 2 and a DHCP address on the first interface:

```
hostname HQ-R1
ip domain name lab.local
username labadmin privilege 15 secret <LAB-PASSWORD>
crypto key generate rsa modulus 2048
ip ssh version 2
line vty 0 4
 login local
 transport input ssh
interface GigabitEthernet1
 ip address dhcp
 no shutdown
```

![Software version and interface state](images/06-c8000v-version-license.png)
*IOS XE 17.12.8 (Dublin), first interface up on its DHCP address.*

## Licensing state

With no Smart Account the router runs in its unlicensed state at the default throughput level:

```
show platform hardware throughput level
show license summary
```

![Throughput level and license summary](images/07-c8000v-throughput-license.png)
*Throughput level 20000 kb/s and no licenses in use. This lab is for control plane and failure behavior, so 20 Mbps per router is sufficient.*

## Serial console

So routers can be reached from the host without VNC, the console is moved to serial:

```
configure terminal
 platform console serial
 end
write memory
reload
```

Afterwards `sudo virsh console hq-r1` opens the router console (leave it with Ctrl+]). Cisco documents the console choice both in GRUB during installation and through the `platform console` command.
