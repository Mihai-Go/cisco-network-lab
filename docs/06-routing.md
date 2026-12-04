# 06 Routing

Three routing roles on one topology: an OSPF and iBGP provider core, and two dual-homed customer sites that peer with both providers over eBGP.

## Plan

| Router | AS | Loopback0 | Role |
|---|---|---|---|
| HQ-R1 | 65010 | 10.20.255.1/32 | Customer, HQ site |
| BR-R1 | 65020 | 10.20.255.2/32 | Customer, branch site |
| ISP1-R | 65100 | 10.20.255.11/32 | Provider core |
| ISP2-R | 65100 | 10.20.255.12/32 | Provider core |

| Prefix | Meaning |
|---|---|
| 10.20.10.0/24 | HQ data LAN (on Loopback10 as a stand-in) |
| 10.20.20.0/24 | HQ voice LAN (Gi4) |
| 10.20.40.0/24 | Branch data LAN (on Loopback10 as a stand-in) |
| 10.20.50.0/24 | Branch voice LAN (Gi4) |
| 10.20.100.0/24 | Point-to-point links, as /30 subnets (see [05](05-links-and-nics.md)) |

Design choices:

- The two provider routers share AS 65100. They run OSPF area 0 on Loopback0 and on the link between them, and form an iBGP session between their loopbacks with `next-hop-self`.
- Each customer peers by eBGP with both providers, so every site has two exits. HQ and the branch each advertise their loopback and LAN prefixes with `network` statements.
- `no bgp default ipv4-unicast` is set everywhere, so each address family is enabled explicitly per neighbor.
- Link subnets are not advertised. Tests that cross an AS boundary therefore use a loopback or LAN address as the source.

## Provider core

```
router ospf 1
 router-id 10.20.255.11
interface Loopback0
 ip ospf 1 area 0
interface GigabitEthernet4
 ip ospf network point-to-point
 ip ospf 1 area 0
```

ISP1-R BGP (ISP2-R mirrors it with its own addresses):

```
router bgp 65100
 bgp router-id 10.20.255.11
 bgp log-neighbor-changes
 no bgp default ipv4-unicast
 neighbor 10.20.100.1 remote-as 65010
 neighbor 10.20.100.1 fall-over bfd
 neighbor 10.20.100.9 remote-as 65020
 neighbor 10.20.255.12 remote-as 65100
 neighbor 10.20.255.12 update-source Loopback0
 !
 address-family ipv4
  neighbor 10.20.100.1 activate
  neighbor 10.20.100.9 activate
  neighbor 10.20.255.12 activate
  neighbor 10.20.255.12 next-hop-self
 exit-address-family
```

## Customer sites

HQ-R1:

```
router bgp 65010
 bgp router-id 10.20.255.1
 bgp log-neighbor-changes
 no bgp default ipv4-unicast
 neighbor 10.20.100.2 remote-as 65100
 neighbor 10.20.100.2 fall-over bfd
 neighbor 10.20.100.6 remote-as 65100
 !
 address-family ipv4
  network 10.20.10.0 mask 255.255.255.0
  network 10.20.20.0 mask 255.255.255.0
  network 10.20.255.1 mask 255.255.255.255
  neighbor 10.20.100.2 activate
  neighbor 10.20.100.6 activate
 exit-address-family
```

BR-R1:

```
router bgp 65020
 bgp router-id 10.20.255.2
 bgp log-neighbor-changes
 no bgp default ipv4-unicast
 neighbor 10.20.100.10 remote-as 65100
 neighbor 10.20.100.14 remote-as 65100
 !
 address-family ipv4
  network 10.20.40.0 mask 255.255.255.0
  network 10.20.50.0 mask 255.255.255.0
  network 10.20.255.2 mask 255.255.255.255
  neighbor 10.20.100.10 activate
  neighbor 10.20.100.14 activate
 exit-address-family
```

The `fall-over bfd` lines belong to the failover test in [07](07-fault-tests.md). The complete configurations are in [`configs/`](../configs/).

## Verification

On ISP1-R, the OSPF neighbor (ISP2-R) is `FULL` on the point-to-point link, ISP2-R's loopback is an OSPF route, and BGP shows both customers and the iBGP peer established:

![OSPF and BGP verification](images/23-ospf-bgp-verification.png)
*ISP1-R: OSPF neighbor FULL, the OSPF route to 10.20.255.12/32, and three established BGP sessions (HQ-R1 and BR-R1 over eBGP with 3 prefixes each, ISP2-R over iBGP with 6).*

HQ-R1 holds two paths to the branch voice LAN, one through each provider, and prefers ISP1-R. The traceroute from the HQ voice LAN to the branch voice LAN crosses exactly one provider router:

![Two paths to the branch voice LAN](images/25-failover-before.png)
*`show ip bgp 10.20.50.0` lists both paths (best via 10.20.100.2), and the route and traceroute follow ISP1-R then BR-R1.*
