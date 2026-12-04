# 01 AWS host

This page records the decisions behind the host that runs every router in the lab, and the configuration that resulted.

## Requirements

- Run four Catalyst 8000V routers now and CUCM plus CUBE later (see the voice repository), all as KVM guests on one machine.
- Hardware virtualization must be available to the guests.
- Keep the cost of an idle lab close to zero, and keep the access surface small.

Sizing target: the four routers use 8 vCPU and 16 GiB. CUCM (small profile, 2 vCPU and 10 GiB) and a CUBE router fit in the same 16 vCPU and 64 GiB.

## Instance choice

I first planned a bare metal instance, because KVM then runs directly on hardware. That plan did not survive contact with the region:

| Option | Outcome |
|---|---|
| `m5zn.metal` (first choice) | Not offered in `eu-north-1`. AWS lists the family in other regions. |
| `c5.metal` or `m5.metal` in the same region | Offered, but both are above four dollars an hour (`c5.metal` was about $4.37 on-demand in December 2026) and need a 96 vCPU quota, which meant another quota request. |
| Another region (Frankfurt) | Would need a new quota request there and a second copy of the images. |
| Nested virtualization on a regular instance | Supported by AWS since February 2026 on several families at no extra charge. Available now, within the existing quota, and much cheaper per hour. |

I checked which families support nested virtualization in the region with the CLI (CloudShell):

```
aws ec2 describe-instance-types --region eu-north-1 \
  --filters "Name=processor-info.supported-features,Values=nested-virtualization" \
  --query "InstanceTypes[].InstanceType" --output text | tr '\t' '\n' | cut -d. -f1 | sort -u

aws ec2 describe-instance-type-offerings --region eu-north-1 --location-type availability-zone \
  --filters Name=instance-type,Values=m7i.4xlarge,m8i.4xlarge,c7i.4xlarge,c8i.4xlarge,r7i.4xlarge,r8i.4xlarge \
  --query 'InstanceTypeOfferings[].[InstanceType,Location]' --output text
```

`m7i` supports nested virtualization and `m7i.4xlarge` is offered in all three Availability Zones, so that is the instance. The `m8i` family was not offered in the region, and `m8id` has local NVMe that is wiped on stop, which is wrong for VM disks.

**Trade-off.** Nested guests are slower than guests on bare metal, which shows mostly during the installation of large images. AWS recommends evaluating bare metal for performance-sensitive or latency-sensitive workloads. A routing lab is neither.

## Final configuration

| Setting | Value |
|---|---|
| Region | `eu-north-1` (Stockholm) |
| Instance type | `m7i.4xlarge`, 16 vCPU, 64 GiB |
| Nested virtualization | Enabled in the launch wizard (Advanced details, CPU options) |
| Image | Rocky Linux 9 (official AWS Marketplace image, x86_64) |
| Root volume | 40 GiB gp3 |
| Data volume | 300 GiB gp3, mounted at `/var/lib/libvirt/images` |
| Inbound access | SSH (22) from a single IPv4 address, nothing else |
| Termination protection | On |
| Instance metadata | IMDSv2 required, hop limit 1 |

Rocky Linux is RHEL-compatible and free, so there is no per-hour license fee on top of the instance.

## Security posture

- Inbound traffic is limited to SSH from one address. The router consoles are reached over serial or through a VNC session that listens on `127.0.0.1` only and is tunneled over SSH.
- IMDSv2 is required with a hop limit of 1, so guests that sit behind the host's NAT cannot reach the instance metadata service.
- The instance used an IAM role with read access to S3 to pull the images. The role was removed after the transfer.
- Images, disks and keys are excluded from git (see `.gitignore`). Router credentials in `configs/` are redacted.

## Cost controls

- A monthly cost budget with email alerts is set before any instance is launched.
- The instance is stopped after every session (stopped, never terminated). A stopped instance costs only for its two volumes.
- Termination protection is on, so a mis-click cannot delete the disks with the lab on them.

## Image staging

The Cisco images are not in this repository. I staged them in a private S3 bucket in the same region (Block Public Access on) and synced them to the host:

```
aws s3 sync s3://<private-bucket>/ /var/lib/libvirt/images/staging/
find /var/lib/libvirt/images/staging -type f -exec ls -l {} +
```

The file sizes on the host matched the originals byte for byte for all eleven files. Transfers inside the region are fast and free of data transfer charges.

## Operational notes

- The public IPv4 address changes on every stop and start. If SSH stops answering, check that the security group still allows the current home address.
- The 300 GiB volume can be grown later but not shrunk, so it was sized for the routers plus CUCM with headroom.
