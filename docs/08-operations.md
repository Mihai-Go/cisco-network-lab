# 08 Operations

Routine procedures for running the lab and keeping its cost and its repository clean.

## Start a session

1. Start the instance and note its new public IPv4 address. If SSH does not answer, update the security group rule with the current home address.
2. On the host, check the data volume and the VMs:
   ```
   df -h /var/lib/libvirt/images
   sudo virsh list --all
   ```
3. Start the routers and wait three to four minutes (four nested boots at once are slow):
   ```
   for r in hq-r1 br-r1 isp1-r isp2-r; do sudo virsh start $r; done
   for ip in 11 12 13 14; do ping -c 1 -W 1 192.168.122.$ip >/dev/null && echo ".$ip up" || echo ".$ip down"; done
   ```
4. Check the control plane on HQ-R1 (`ssh labadmin@192.168.122.11`):
   ```
   show ip bgp summary
   show bfd neighbors
   ```

## Reach a router

| Method | Command |
|---|---|
| SSH | `ssh labadmin@192.168.122.<11-14>` from the host |
| Serial console | `sudo virsh console <vm>` (leave with Ctrl+]) |
| Through the host from a laptop | `ssh -i <key>.pem -J rocky@<host> labadmin@192.168.122.<11-14>` |

## Save and stop

Router configuration is only kept if it is saved, so every router is saved before the VMs are stopped:

```
for ip in 11 12 13 14; do ssh labadmin@192.168.122.$ip "write memory"; done
for r in hq-r1 br-r1 isp1-r isp2-r; do sudo virsh shutdown $r; done
sudo virsh list --all
```

When all VMs show `shut off`, stop the instance from the EC2 console (stop, not terminate). Do not save while a fault test has a link shut down.

## Rebuild a router

The template `c8000v-base` is never started, so a router can be replaced from it:

```
sudo virsh destroy isp2-r
sudo virsh undefine isp2-r --remove-all-storage
sudo virt-clone --original c8000v-base --name isp2-r --file /var/lib/libvirt/images/isp2-r.qcow2
```

The new VM has a new MAC address. Attach its NICs in link-plan order (the matching lines of [`host/lab-nics.sh`](../host/lab-nics.sh)), give the new MAC a DHCP reservation (see [`host/dhcp-reserve.sh`](../host/dhcp-reserve.sh)), and paste its configuration from `configs/`.

## Collect configurations for the repository

[`host/collect-configs.sh`](../host/collect-configs.sh) saves each router's running configuration with the credential lines and the self-signed certificate removed:

```
./host/collect-configs.sh ./configs
grep -n -i -E "secret|password|certificate|crypto pki" configs/*.cfg
```

The `grep` should show only `<REDACTED>` lines.

## Before every commit

```
git status
git diff --staged | grep -n -i -E "secret|password|AKIA|BEGIN .*PRIVATE|\.pem"
```

Nothing should match except placeholders. Images (`*.iso`, `*.ova`, `*.qcow2`) and keys (`*.pem`) are excluded by `.gitignore`.
