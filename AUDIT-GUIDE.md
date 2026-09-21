# connect — AUDIT-GUIDE (Div-01 AdminSys)

Project: `connect` — Zone01 Athens Div-01 AdminSys.
Goal: fix duplicate-IP conflict on `machine2` (static fix), then make it dynamic via `box` DHCP, proving `~0% packet loss` in both states.

Source of truth:
- `README.md` — exact copy of subject (`/tmp/opencode/01-public/subjects/connect/README.md`)
- `audit.md` — exact copy of audit questionnaire (`.../connect/audit/README.md`)

Credentials (all 3 VMs):
- login: `root`
- password: a single space (`' '`) — i.e. press `Space` then `Enter`. No visible characters.

---

## 1. Topology (must be able to explain this to auditor)

```
        N E T W O R K S                C O M P U T E R S
_______________________________     ________________________

.-----------------------------.
|          Internet           |
'-----------------------------'
               ^
               |
               v
.-----------------------------.
|              NAT            |
|                             |
|         DHCP server         |     .----------------------.
|          DNS server         |     |         box          |
|                             |     |                      |
|              (10.0.2.2) NIC |<--->|  INT_2 (10.0.2.15)   |
|                             |     |   ^                  |
'-----------------------------'     |   |                  |
.-----------------------------.     |   |                  |
|      Internal Network       |     |   | DHCP server      |
|                             |     |   v                  |
|                           |<----->|  INT_1 (192.168.0.1) |
|                           | |     |                      |
|                           | |     '----------------------'
|                           | |     .----------------------.
|                           | |     |       machine1       |
|                           | |     |                      |
|                           |<----->|  INT_1 (192.168.0.2) |
|                           | |     |                      |
|                           | |     '----------------------'
|                           | |     .----------------------.
|                           | |     |       machine2       |
|                           | |     |                      |
|                           |<----->|  INT_1 (192.168.0.2) |  <-- CONFLICT, you fix this
|                             |     |                      |
'-----------------------------'     '----------------------'
```

Key facts:
- `box` is the gateway + router. It has 2 NICs:
  - `INT_2 / NAT` → `10.0.2.15` (gets Internet via VirtualBox/UTM NAT at `10.0.2.2` which is DHCP+DNS).
  - `INT_1 / Internal Network` → `192.168.0.1`, acting as **DHCP server + gateway** for the internal LAN.
- `machine1`: `INT_1 192.168.0.2` (static, do NOT touch).
- `machine2`: `INT_1 192.168.0.2` (static, duplicate → breakage). You only control `machine2`.
- `box` must be configured to use the NAT network per diagram, otherwise nothing routes to Internet.
- Symptom before fix: `timeout --signal SIGINT 1m ping google.com` on machine2 shows **>10% loss** (flapping, duplicate-IP race with machine1).
- After static fix (e.g. `192.168.0.3/24`): loss drops to **~0%**.
- After DHCP fix (IP leased from box, e.g. `192.168.0.x`): loss stays **~0%**.

VM files:
- VirtualBox: `01_connect_box.tar.gz`, `01_connect_machine1.tar.gz`, `01_connect_machine2.tar.gz` from `https://assets.01-edu.org/sys/`
- UTM (Mac): `01_connect_box.utm.zip`, `01_connect_machine1.utm.zip`, `01_connect_machine2.utm.zip`

---

## 2. Audit question coverage (5 checks → 4 demos)

Audit file (`audit.md`) contains:

### Functional
#### Q1 — Is virtualization software installed?
#### Q2 — Are the 3 VMs, 01_connect_box, 01_connect_machine1, and 01_connect_machine2 properly added to the virtualization software?

### General
#### Q3 — Ask the auditee to start the 3 VMs in Virtual Box. Ask him to change the IP address of machine2. → `timeout --signal SIGINT 1m ping google.com`. Is the number of lost packets close to 0%?
#### Q4 — Ask the auditee [to] make the IP address dynamic and explain the process. (no ping in this line, explanation only)
#### Q5 — Ask the auditee this command `timeout --signal SIGINT 1m ping google.com`. Is the number of lost packets still close to 0%?

So in practice: Q1+Q2 = inspection, Q3 = static-fix demo + 1-min ping, Q4 = DHCP demo + explanation, Q5 = 1-min ping again.

Each is detailed below with exact commands and pass criteria.

---

## 3. Q1 — Virtualization installed? (pass criteria + commands)

Auditor will look at your host (not inside VMs) and may ask version.

VirtualBox (Linux):
```bash
which VirtualBox VBoxManage
VBoxManage --version
VBoxManage list vms
VBoxManage list runningvms
```

UTM (macOS alternative, accepted per subject):
```bash
ls /Applications/UTM.app
# + show the 3 .utm VMs in UTM library GUI
```

Pass: `VBoxManage --version` prints e.g. `7.x.x`, `list vms` shows the 3 VMs. Or UTM installed with 3 VMs visible.
Fail: no hypervisor, or version command errors.

Tip: have the VirtualBox Manager GUI open with the 3 VMs listed before audit starts.

---

## 4. Q2 — 3 VMs properly added?

Auditor checks names exactly:
- `01_connect_box`
- `01_connect_machine1`
- `01_connect_machine2`

Show:
```bash
VBoxManage list vms
# expected (UUIDs differ):
# "01_connect_box" {xxxx}
# "01_connect_machine1" {xxxx}
# "01_connect_machine2" {xxxx}
```

And in GUI: 3 entries, each with 2 NICs visible under Settings → Network (box: NAT + Internal Network `INT_1`; machine1/machine2: Internal Network `INT_1`).

Network names matter:
- VirtualBox → Internal Network name must be identical on all 3 (subject uses `INT_1`). Case-sensitive. If box uses `intnet` and machines use `INT_1`, they are isolated → 100% loss. Fix in Settings → Network → Adapter 2 → Internal Network → Name: `INT_1`.
- Box Adapter 1 must be `NAT` (not NAT Network, not Bridged) to match `10.0.2.15` diagram.

If auditor asks you to re-import: `Machine → Add... → select .vbox file` from extracted `.tar.gz`.

Pass: all 3 listed, names exact, network attachments correct.

---

## 5. Q3 — Change IP of machine2 → ~0% loss (STATIC FIX)

This is the core demo. Steps in order:

### 5.1 Start order + login
1. Start `01_connect_box` first, wait ~30s (DHCP + routing must be up).
2. Start `machine1`, then `machine2`.
3. On `machine2` console, login `root` / password `<Space>` + Enter.

### 5.2 Diagnose (show auditor you understand the conflict)

Legacy (ifupdown / `/etc/network/interfaces` — what these Debian images use):
```bash
ip addr
ip route
cat /etc/network/interfaces
cat /etc/resolv.conf
ping -c 4 192.168.0.1
ping -c 4 192.168.0.2
ping -c 4 8.8.8.8
```

Modern (for comparison / if image uses netplan or NetworkManager):
```bash
ip addr
ip route
cat /etc/netplan/*.yaml 2>/dev/null; cat /etc/netplan/*.yml 2>/dev/null
nmcli device status
nmcli connection show
ping google.com -c 4
```

What auditor expects to see pre-fix:
- `ip addr` on machine2 shows `inet 192.168.0.2/24` on `enp0sX` (interface name varies: `enp0s3`, `enp0s8`, `eth0` — always discover via `ip addr`, never assume).
- `cat /etc/network/interfaces` shows static `address 192.168.0.2`.
- `ping -c 4 192.168.0.1` shows intermittent loss / high latency; `ip neigh` flaps.
- `timeout --signal SIGINT 1m ping google.com` shows >10% loss (the subject's stated symptom).

Duplicate-IP proof (use if auditor doubts the diagnosis):
```bash
ip neigh
arping -I enp0s3 192.168.0.2 -c 4
# if 2 distinct MACs reply for 192.168.0.2 → duplicate confirmed
# replace enp0s3 with your actual INT_1 interface from `ip addr`
```

Find your INT_1 interface name:
```bash
ip -o addr show | grep 192.168.0
ip link
# typically enp0s3 or enp0s8; use whatever has 192.168.0.2
```

### 5.3 Static fix — Option A: persistent (PREFERRED for audit, survives reboot)

Edit `/etc/network/interfaces`. Example (full file in `interfaces.static.example`):

```
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback

auto enp0s3
iface enp0s3 inet static
    address 192.168.0.3/24
    gateway 192.168.0.1
    dns-nameservers 8.8.8.8 10.0.2.2
```

Commands:
```bash
cat /etc/network/interfaces
# edit: change address 192.168.0.2 → 192.168.0.3/24 (any free .3-.254 except .1/.2)
nano /etc/network/interfaces
# or:
# sed -i 's/192.168.0.2/192.168.0.3/' /etc/network/interfaces

cat /etc/network/interfaces   # show auditor the change

ifdown enp0s3 && ifup enp0s3
# if ifdown/ifup complains, use:
systemctl restart networking
# or per-interface:
# ifdown --force enp0s3; ifup enp0s3

ip addr   # must now show 192.168.0.3/24, NO 192.168.0.2
ip route  # must show: default via 192.168.0.1 dev enp0s3 ; 192.168.0.0/24 dev enp0s3
```

> Replace `enp0s3` with your real interface everywhere. If file uses `eth0`, keep `eth0`.

NetworkManager variant (only if `nmcli` manages the iface):
```bash
nmcli device status
nmcli connection show
CONN=$(nmcli -t -f NAME connection show --active | head -n1)
nmcli connection modify "$CONN" ipv4.method manual ipv4.addresses 192.168.0.3/24 ipv4.gateway 192.168.0.1 ipv4.dns "8.8.8.8,10.0.2.2"
nmcli connection down "$CONN" && nmcli connection up "$CONN"
ip addr
```

Netplan variant (only if `/etc/netplan/*.yaml` exists):
```yaml
network:
  version: 2
  ethernets:
    enp0s3:
      addresses: [192.168.0.3/24]
      routes:
        - to: default
          via: 192.168.0.1
      nameservers:
        addresses: [8.8.8.8, 10.0.2.2]
```
```bash
netplan apply
ip addr
```

### 5.4 Static fix — Option B: live/ephemeral (fast, but reboot loses it)

Useful if `ifup` is broken or to demo instantly before persisting:
```bash
IFACE=enp0s3  # set to your interface
ip addr del 192.168.0.2/24 dev $IFACE 2>/dev/null; true
ip addr add 192.168.0.3/24 dev $IFACE
ip link set $IFACE up
ip route replace default via 192.168.0.1 dev $IFACE
ip addr
ip route
```

Always follow Option B with Option A so the fix persists — auditor may reboot.

### 5.5 Verify static fix (do BEFORE calling the 1-min ping)

```bash
ping -c 4 192.168.0.1     # gateway: must be 0% loss
ping -c 4 8.8.8.8         # Internet via box NAT: must be 0% loss
ping -c 4 google.com      # DNS + routing: must be 0% loss
ip neigh                  # 192.168.0.1 → one stable MAC, state REACHABLE/STALE, no FAILED
```

Then the audit command (takes exactly 1 minute):
```bash
timeout --signal SIGINT 1m ping google.com
```

Expected output (pass = ~0% loss):
```
PING google.com (...) 56(84) bytes of data.
64 bytes from ...: icmp_seq=1 ttl=63 time=20.1 ms
64 bytes from ...: icmp_seq=2 ttl=63 time=18.4 ms
... ( ~60 lines, no long gaps )
^C
--- google.com ping statistics ---
60 packets transmitted, 60 received, 0% packet loss, time 59060ms
rtt min/avg/max/mdev = 15.123/22.456/45.789/5.123 ms
```

Pass threshold: `0% packet loss` (auditor wording: "close to 0%" — accept 0-1%; 1 lost packet out of ~60 due to NAT jitter is still explainable, but aim for 0).
Fail example (still conflicted): `60 packets transmitted, 45 received, 25% packet loss`.

If still lossy after `.3`: you picked a colliding IP, wrong gateway, wrong interface, or box NAT misconfigured. See §8 troubleshooting.

---

## 6. Q4 — Make IP dynamic (DHCP) + explain

Auditor asks you to convert machine2 to DHCP (leased from box) and **explain the process**. Narrate while typing:

> "Machine2 currently has a static IP. I will change its config to DHCP so it broadcasts a DHCPDISCOVER on INT_1, the box's DHCP server on 192.168.0.1 offers an address, and dhclient configures IP + route + resolv.conf automatically. This avoids future conflicts."

Legacy (`/etc/network/interfaces`) — preferred:
```bash
cat /etc/network/interfaces   # show static block first

nano /etc/network/interfaces
# Replace static block with:
#   auto enp0s3
#   iface enp0s3 inet dhcp
# (full file in interfaces.dhcp.example)
# Keep loopback stanza untouched.

cat /etc/network/interfaces   # show auditor the dhcp line

# Renew lease:
dhclient -r enp0s3; dhclient -v enp0s3
# or:
# ifdown enp0s3 && ifup enp0s3
# systemctl restart networking

ip addr    # now shows a DHCP-leased 192.168.0.x/24 (NOT .1, NOT .2), e.g. .4 / .100
ip route   # default via 192.168.0.1 must be present (from DHCP)
cat /etc/resolv.conf   # nameserver filled (via DHCP or box forward)
cat /var/lib/dhcp/dhclient*.leases 2>/dev/null | tail -30  # optional: prove lease from 192.168.0.1
```

Minimal one-liner variant (no file edit, ephemeral — only for demo, then persist via file):
```bash
dhclient -v enp0s3
ip addr
```

NetworkManager variant:
```bash
nmcli connection modify "$CONN" ipv4.method auto
nmcli connection down "$CONN" && nmcli connection up "$CONN"
```

Netplan variant:
```yaml
network:
  version: 2
  ethernets:
    enp0s3:
      dhcp4: true
```
```bash
netplan apply
```

Explain DHCP DORA if asked: Discover → Offer (box) → Request → Ack. Server = `192.168.0.1` (box INT_1). Client = `dhclient` / `ifup` / `NetworkManager`. Lease file proves it.

---

## 7. Q5 — Verify dynamic still ~0% loss

Same as Q3 verification, after DHCP:

```bash
ping -c 4 192.168.0.1
ping -c 4 8.8.8.8
timeout --signal SIGINT 1m ping google.com
```

Expected: again `0% packet loss`, IP now dynamic (`ip addr` shows leased address, `cat /etc/network/interfaces` shows `inet dhcp`).

If auditor wants proof it is really dynamic: `cat /etc/network/interfaces` (shows `dhcp`), `dhclient -v` output, lease file, and `ip addr` differing from the earlier static `.3`.

---

## 8. Troubleshooting cheat-sheet

| Symptom | Cause | Fix |
|---|---|---|
| `ping 192.168.0.1` → `Destination Host Unreachable` / 100% loss | Wrong Internal Network name; box off; wrong iface | `ip addr`, check VBox Settings → Internal Network = `INT_1` on all; box must be running |
| `ping 8.8.8.8` works but `ping google.com` fails | DNS broken | `cat /etc/resolv.conf` → need `nameserver 8.8.8.8` or `10.0.2.2`; add via `dns-nameservers` + `ifup`, or `echo nameserver 8.8.8.8 > /etc/resolv.conf` (temp) |
| Still >10% loss after `.3` | `.3` also taken; stale `192.168.0.2` still assigned; gateway missing | `ip addr` must show ONLY `.3`; `ip addr del 192.168.0.2/24 dev enp0s3`; `ip route` must have default via `.1`; `arping -I enp0s3 192.168.0.3 -c 3` should show single MAC |
| `dhclient` hangs, no offer | Box DHCP down / box not on NAT+INT_1 | Reboot box, verify box has `10.0.2.15` + `192.168.0.1` via `ip addr` on box; retry `dhclient -r enp0s3 && dhclient -v enp0s3` |
| `ifdown: interface not configured` | Name mismatch in interfaces file | `ip link` to get real name; edit file to match; use `ifdown --force` / `systemctl restart networking` |
| Two IPs on one iface (`ip addr` shows `.2` + `.3`) | Old addr not deleted | `ip addr del 192.168.0.2/24 dev enp0s3` |
| `ip neigh` shows `FAILED` for `.1` | L2 disconnected | Check cable-connected checkbox in VBox Settings → Network → Advanced |
| Login fails | Wrong password | Password is ONE SPACE, not empty, not `password`. Type `root`, press Space once, Enter |

Duplicate-IP detection refresher:
```bash
ip neigh show
arping -I enp0s3 192.168.0.2 -c 4
# two MACs answering = conflict; after fix, arping your new IP shows one MAC
```

Box-side sanity (if allowed to open box console, same root/space login):
```bash
ip addr    # expect 10.0.2.15 on NAT iface + 192.168.0.1 on INT_1 iface
ip route
ping -c 3 8.8.8.8
ping -c 3 google.com
```

---

## 9. Auditor demo script (copy-paste, ~4 min + 2×1-min pings)

Run on **machine2** (root/space). Replace `enp0s3` if `ip addr` shows different name.

```bash
# --- 0. DIAGNOSE (Q3 intro) ---
ip addr; ip route; cat /etc/network/interfaces; cat /etc/resolv.conf
ping -c 4 192.168.0.1
timeout --signal SIGINT 1m ping google.com   # BEFORE (optional: shows >10% loss if still .2)

# --- 1. STATIC FIX (Q3) ---
nano /etc/network/interfaces   # set: iface enp0s3 inet static / address 192.168.0.3/24 / gateway 192.168.0.1
cat /etc/network/interfaces
ifdown enp0s3 && ifup enp0s3 || systemctl restart networking
ip addr; ip route
ping -c 4 192.168.0.1; ping -c 4 8.8.8.8
timeout --signal SIGINT 1m ping google.com   # Q3 GRADED — expect 0% loss

# --- 2. DHCP FIX (Q4) ---
nano /etc/network/interfaces   # set: iface enp0s3 inet dhcp
cat /etc/network/interfaces
dhclient -r enp0s3; dhclient -v enp0s3
ip addr; ip route; cat /etc/resolv.conf
ping -c 4 192.168.0.1; ping -c 4 8.8.8.8
timeout --signal SIGINT 1m ping google.com   # Q5 GRADED — expect 0% loss
```

Automated version: `bash network-fix.sh` (static `.3` → verify → DHCP → verify). Manual `nano` steps above are what the auditor wants to SEE; use the script as backup/proof.

Reference files in this pack:
- `commands.sh` — read-only diagnostic + verify commands (safe to run anytime).
- `network-fix.sh` — performs static fix then DHCP fix with verification.
- `interfaces.static.example` — persistent static config (`192.168.0.3/24`).
- `interfaces.dhcp.example` — persistent DHCP config.
- `README.md`, `audit.md` — exact subject + audit copies.

---

## 10. Per-question file coverage (for auditor cross-check)

- Q1 virtualization installed → §3 + `commands.sh` (`VBoxManage --version`, `list vms`).
- Q2 3 VMs added → §4 + `commands.sh` (`list vms`, network-name checks).
- Q3 change IP → 0% loss → §5 + `network-fix.sh` (static phase) + `interfaces.static.example` + `commands.sh` verify block.
- Q4 dynamic + explain → §6 + `network-fix.sh` (dhcp phase) + `interfaces.dhcp.example`.
- Q5 still 0% loss → §7 + `network-fix.sh` verify phase + expected outputs in §5.5/§7.
- Topology/NAT+Dhcp roles → §1.
- Legacy+modern commands (`ip addr/route`, `interfaces`, `netplan`, `ping`, `nmcli`, `dhclient`) → §5.2–§5.3, §6, `commands.sh`.
- Credentials root/space → top of file + §5.1.
- Troubleshooting (`arping`, `ip neigh`) → §8.
