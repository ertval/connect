#!/bin/bash
# connect — commands.sh : read-only diagnostics + audit verification (safe to run on machine2 as root)
# Usage: bash commands.sh [iface]
# If iface omitted, auto-detects the interface holding 192.168.0.x
set -u
IFACE="${1:-$(ip -o addr show | grep '192\.168\.0\.' | awk '{print $2}' | head -n1)}"
[ -z "${IFACE:-}" ] && IFACE="enp0s3"
echo "=== [connect] diagnostics (iface=$IFACE) ==="
echo "--- ip addr ---"; ip addr || true
echo "--- ip route ---"; ip route || true
echo "--- ip neigh ---"; ip neigh || true
echo "--- /etc/network/interfaces ---"; cat /etc/network/interfaces 2>/dev/null || echo "(no /etc/network/interfaces)"
echo "--- /etc/netplan ---"; cat /etc/netplan/*.yaml 2>/dev/null; cat /etc/netplan/*.yml 2>/dev/null; cat /etc/netplan/* 2>/dev/null || echo "(no netplan)"
echo "--- NetworkManager ---"; nmcli device status 2>/dev/null || echo "(no nmcli)"
echo "--- resolv.conf ---"; cat /etc/resolv.conf 2>/dev/null || true
echo "--- leases ---"; cat /var/lib/dhcp/dhclient*.leases 2>/dev/null | tail -20 || echo "(no leases)"
echo "=== quick reachability ==="
ping -c 4 192.168.0.1 || true
ping -c 4 8.8.8.8 || true
ping -c 4 google.com || true
echo "=== duplicate-IP check ==="
echo "arping 192.168.0.2 on $IFACE:"; arping -I "$IFACE" 192.168.0.2 -c 3 2>&1 || echo "(arping not available: apt-get install iputils-arping)"
echo "=== 1-min audit pings (run when asked) ==="
echo "timeout --signal SIGINT 1m ping google.com"
