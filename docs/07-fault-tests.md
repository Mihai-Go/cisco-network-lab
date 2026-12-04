# 07 Fault tests

Three investigations on the running lab: two reachability problems diagnosed with evidence, and a failover measurement before and after BFD. Each follows the same method: state the symptom, isolate the layer, change one thing, repeat the test.

## Case 1: the HQ voice LAN is unreachable from the branch

**Symptom.** From HQ-R1, a ping to the branch voice LAN (10.20.50.1) failed both with the default source and with the HQ voice LAN address (10.20.20.1) as the source. A ping from HQ's loopback to BR-R1's loopback succeeded.

**Diagnosis.**

1. The loopback-to-loopback ping works, so the routing between the two sites is in place.
2. A ping without a source uses the outgoing link address (10.20.100.1), and link subnets are not advertised, so the reply has no route back. That one is expected behavior and is why cross-AS tests use loopback or LAN sources.
3. The ping from the voice LAN address still fails, so the return path to 10.20.20.0/24 is missing. `show ip bgp neighbors 10.20.100.2 advertised-routes` on HQ-R1 lists the data LAN, the loopback and the learned branch prefixes, but not 10.20.20.0/24.
4. The interface is up and the connected route exists, so the prefix is simply not announced. BGP only originates a prefix that has a matching `network` statement, and HQ-R1's BGP section had no statement for 10.20.20.0/24.

![Diagnosis on HQ-R1](images/18-bgp-voice-lan-diagnosis.png)
*Connected route present, loopback ping 5/5, voice LAN pings 0/5, advertised routes without 10.20.20.0/24.*

**Fix and verification.** One statement added:

```
router bgp 65010
 address-family ipv4
  network 10.20.20.0 mask 255.255.255.0
```

![Fix and verification](images/19-bgp-voice-lan-fix.png)
*The prefix is now originated (`Local ... valid, sourced, best`), the advertised routes list six prefixes, and the ping and traceroute from 10.20.20.1 reach the branch through 10.20.100.2 and then 10.20.100.9.*

## Case 2: no OSPF adjacency between the two provider routers

**Symptom.** On ISP2-R, `show ip ospf neighbor` was empty and the iBGP session to ISP1-R never came up (iBGP between loopbacks depends on OSPF to learn them).

**Diagnosis.**

1. Layer 3 is fine: a ping between 10.20.100.17 and 10.20.100.18 succeeds (the first probe is lost while ARP resolves).
2. ISP2-R has OSPF enabled on Gi4 in area 0 as a point-to-point interface, with zero neighbors.
3. To find out which side is silent, the hellos were captured on the host bridge that connects the two routers:

```
sudo tcpdump -ni br-isp12 -c 8 proto 89
```

![ISP2-R state](images/20-ospf-adjacency-diagnosis.png)
*ISP2-R: link ping works, Gi4 is in area 0 as P2P with 0/0 neighbors, neighbor table empty.*

![Capture before the fix](images/21-bridge-capture-before.png)
*Hellos arrive only from 10.20.100.18 (ISP2-R) every 10 seconds. ISP1-R sends none.*

4. On ISP1-R, `show ip ospf interface brief` listed only Loopback0, and Gi4 had no OSPF configuration.

**Fix and verification.** OSPF was enabled on the interface with the same network type as the peer:

```
router ospf 1
 router-id 10.20.255.11
interface Loopback0
 ip ospf 1 area 0
interface GigabitEthernet4
 ip ospf network point-to-point
 ip ospf 1 area 0
```

![ISP1-R fix](images/22-isp1-ospf-fix.png)
*Gi4 now appears in area 0 as P2P with 1/1 neighbors.*

![Capture after the fix](images/24-bridge-capture-after.png)
*Hellos now come from both 10.20.100.17 and 10.20.100.18.*

The adjacency reaches `FULL`, ISP2-R's loopback is learned through OSPF, and the iBGP session establishes (see the verification screenshot in [06](06-routing.md)).

The useful technique here is capturing on the host bridge: it is the equivalent of a tap on the cable, and it shows which side of a link is transmitting without touching either router.

## Case 3: link failure, with and without BFD

**Scenario.** HQ-R1 reaches the branch voice LAN through ISP1-R (best path) and has ISP2-R as an alternative. The HQ-ISP1 link is shut down on HQ-R1's side while a continuous ping runs from 10.20.20.1 to 10.20.50.1 with a 1 second timeout. Each lost probe is about one second of outage.

**Baseline.** Before the failure, HQ-R1 has two paths to 10.20.50.0/24 and prefers the one through 10.20.100.2.

![Before the failure](images/25-failover-before.png)
*Two BGP paths, best via ISP1-R, and a traceroute through ISP1-R.*

With the link shut, HQ-R1 moves to the path through ISP2-R almost immediately, but traffic does not flow end to end until the rest of the network has reconverged. The traceroute below was taken during that window: the first hop (ISP2-R) answers, and nothing after it.

![During the failure, no BFD](images/26-failover-after-no-bfd.png)
*BGP session to 10.20.100.2 is down and the traceroute stalls after the first hop.*

**Enabling BFD.** BFD is configured on both ends of the HQ-ISP1 link and tied to the BGP neighbor. The 500 ms interval is deliberately conservative for nested virtual machines.

HQ-R1:

```
interface GigabitEthernet2
 bfd interval 500 min_rx 500 multiplier 3
router bgp 65010
 neighbor 10.20.100.2 fall-over bfd
```

ISP1-R:

```
interface GigabitEthernet2
 bfd interval 500 min_rx 500 multiplier 3
router bgp 65100
 neighbor 10.20.100.1 fall-over bfd
```

![BFD session up](images/27-bfd-up.png)
*The BFD session between 10.20.100.1 and 10.20.100.2 is Up, and both BGP neighbors still show their prefix counts.*

**Result.** The same test, repeated with BFD:

| Test | Probes sent | Replies | Lost | Approx. outage |
|---|---|---|---|---|
| No BFD | 10,000 | 9,949 | 51 | about 51 s |
| BFD 500 ms x 3 | 48,303 | 48,301 | 2 | about 2 s |

![BFD result](images/28-bfd-result.png)
*`Success rate is 99 percent (48301/48303)` with BFD enabled.*

BFD declares the neighbor down after three missed 500 ms intervals, which is about 1.5 seconds and agrees with the two lost probes.

**Reading the result.** These are single runs, measured with a one-second probe timeout. A virtual link does not carry physical link state to the far end, so without BFD the neighbor on the other side of a shut interface typically learns about the failure only through protocol timers. I did not trace the exact sequence behind the 51 second figure, and I would not claim a cause for it beyond that.

**Next.** BFD on the remaining links, then repeat the test on the branch side and on the ISP1-ISP2 link.
