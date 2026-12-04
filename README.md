# Cisco Network Lab

A four-router enterprise WAN lab built on Cisco Catalyst 8000V (IOS XE 17.12), running as nested KVM guests on a single AWS instance. It covers OSPF, iBGP and eBGP with dual-homed customer sites, BFD-based failover, and the Linux, KVM and AWS groundwork that makes a virtual lab repeatable.

Every claim in this repository comes with a command, a capture or a measured result. Anything not yet built is listed as planned.

![Lab topology](docs/images/topology.svg)

## Headline result

Link failure between HQ and its primary provider router, measured with a continuous ping from the HQ voice LAN (10.20.20.1) to the branch voice LAN (10.20.50.1), 1 second probe timeout:

| Configuration | Probes sent | Replies | Lost | Approx. outage |
|---|---|---|---|---|
| BGP timers only | 10,000 | 9,949 | 51 | about 51 s |
| BFD (500 ms x 3) on the link | 48,303 | 48,301 | 2 | about 2 s |

Single run per configuration, measured to the nearest second. Details and captures are in [docs/07-fault-tests.md](docs/07-fault-tests.md).

## Status

| Area | Status | Notes |
|---|---|---|
| AWS host, nested KVM, storage | Built and tested | m7i.4xlarge, Rocky Linux 9, `virt-host-validate` passes |
| C8000V install from ISO, serial console | Built and tested | IOS XE 17.12.8, unlicensed (20 Mbps) |
| Router template and cloning | Built and tested | `virt-clone` from a never-started template |
| Management network | Built and tested | Fixed leases by MAC, management VRF |
| Isolated link bridges and NIC plan | Built and tested | Seven bridges, NIC order verified by MAC |
| OSPF (provider core), iBGP, eBGP | Built and tested | Full reachability between both voice LANs |
| BFD on the HQ-ISP1 link | Built and tested | Outage reduced from about 51 s to about 2 s |
| BFD on the other links | Planned | Same method, one link at a time |
| BGP policy (local preference, prepending, prefix lists) | Planned | |
| BGP and OSPF authentication | Planned | |
| IPsec between HQ and the branch | Planned | |
| QoS for voice across the provider path | Planned | |
| CUCM and CUBE on the HQ voice LAN | Planned | Separate repository, `cisco-voice-lab` |

## Stack

| Layer | Choice |
|---|---|
| Cloud | AWS EC2 `m7i.4xlarge` (16 vCPU, 64 GiB) in `eu-north-1` |
| Host OS | Rocky Linux 9 |
| Virtualization | KVM and QEMU with libvirt, nested virtualization enabled |
| Routers | Cisco Catalyst 8000V 17.12.8, 2 vCPU and 4 GiB each, virtio NICs |
| Storage | 40 GiB gp3 root, 300 GiB gp3 data volume (XFS) for VM disks |
| Access | SSH from a single address, router consoles over serial and VNC through an SSH tunnel |
| Diagnostics | `virsh`, `tcpdump` on the host bridges, IOS `show` commands |

## Design decisions in brief

- **Nested virtualization on a regular instance, not bare metal.** The metal instance I first planned was not offered in the region, and the metal types that were cost more than four dollars an hour and needed a larger vCPU quota. A general purpose instance with nested virtualization costs a fraction of that. The trade-off is slower guests. See [docs/01-aws-host.md](docs/01-aws-host.md).
- **ISO install onto a blank disk.** Cisco's KVM guide does not support OVA deployment, and the VMDKs in the OVA are empty disks, so the router is installed from the ISO. See [docs/03-first-router.md](docs/03-first-router.md).
- **Template and fixed leases.** Routers are cloned from a template that is never started, and each gets a DHCP reservation by MAC so management addresses are stable. See [docs/04-cloning-and-management.md](docs/04-cloning-and-management.md).
- **Isolated bridges as cables.** Each router-to-router link is its own libvirt network with no IP on the host, and the NIC order is verified against the router's own MAC addresses. See [docs/05-links-and-nics.md](docs/05-links-and-nics.md).

## Documentation

| Page | Contents |
|---|---|
| [01 AWS host](docs/01-aws-host.md) | Region, instance choice, security, cost controls, image staging |
| [02 KVM host](docs/02-kvm-host.md) | Packages, data volume, validation |
| [03 First router](docs/03-first-router.md) | ISO install, console, licensing |
| [04 Cloning and management](docs/04-cloning-and-management.md) | Template, fixed leases, management VRF |
| [05 Links and NICs](docs/05-links-and-nics.md) | Bridges, NIC order, link tests |
| [06 Routing](docs/06-routing.md) | Addressing, OSPF, iBGP, eBGP |
| [07 Fault tests](docs/07-fault-tests.md) | Three diagnoses and the BFD failover comparison |
| [08 Operations](docs/08-operations.md) | Start and stop, config collection, rebuild |

## Repository layout

```
.
├── README.md
├── docs/                 walkthrough pages and images
├── host/                 scripts used on the KVM host
├── configs/              redacted running configs of the four routers
└── .gitignore            keeps images, disks and keys out of git
```

## Notes and limitations

- **Unlicensed routers.** With no Smart Account the routers run at the default 20 Mbps throughput level (`show platform hardware throughput level`). The lab is for control plane and failure behavior, not performance benchmarks.
- **Nested virtualization overhead.** Guests run slower than on bare metal, which AWS recommends evaluating for performance-sensitive work. Routing protocols and these tests are not affected in practice.
- **Failover numbers** are single runs with one-second resolution.
- **Virtual links** between guests do not carry physical link state, so a one-sided shutdown is typically not signaled to the neighbor. That is part of why BFD matters here.
- **Default services.** The HTTP and HTTPS servers on the routers are left at the image default (enabled). The lab network is isolated and has no inbound access.
- **Shared SSH host key.** The routers are clones, so they share one SSH host key. This is acceptable in an isolated lab and noted for completeness.
- **No Cisco software is included.** Obtain images through your own Cisco entitlement. Credentials in the configs are redacted.

## Roadmap

1. BFD on the remaining links, then BGP policy with before and after path tables.
2. Authentication for BGP and OSPF.
3. IPsec between HQ and the branch, with routing over the tunnel.
4. QoS for voice across the provider path.
5. Voice integration (CUCM 15 and CUBE on the HQ voice LAN) in the separate `cisco-voice-lab` repository.

## Related

- [home-lab-voip](https://github.com/Mihai-Go/home-lab-voip): SIP, SBC and PBX labs that this network is meant to carry.
