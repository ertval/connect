#!/bin/bash
# connect — network-fix.sh : fix machine2 IP statically (192.168.0.3/24) then switch to DHCP via box (192.168.0.1)
# Run ON machine2 as root (login root, password = single space).
# Usage: sudo bash network-fix.sh [--iface enp0s3] [--static-ip 192.168.0.3] [--gateway 192.168.0.1] [--skip-dhcp] [--skip-static]
set -u
IFACE=""; STATIC_IP="192.168.0.3"; GATEWAY="192.168.0.1"; DO_STATIC=1; DO_DHCP=1
while [ $# -gt 0 ]; do case "$1" in
  --iface) IFACE="$2"; shift 2;;
  --static-ip) STATIC_IP="$2"; shift 2;;
  --gateway) GATEWAY="$2"; shift 2;;
  --skip-static) DO_STATIC=0; shift;;
  --skip-dhcp) DO_DHCP=0; shift;;
  *) echo "unknown arg $1"; exit 2;;
esac; done
if [ -z "$IFACE" ]; then IFACE=$(ip -o addr show | grep '192\.168\.0\.' | awk '{print $2}' | head -n1); [ -z "$IFACE" ] && IFACE=$(ip -o link show | awk -F': ' '{print $2}' | grep -v lo | head -n1); fi
echo "[connect] using iface=$IFACE static=$STATIC_IP gw=$GATEWAY"
backup() { [ -f /etc/network/interfaces ] && cp -a /etc/network/interfaces "/etc/network/interfaces.bak.$(date +%s)" && echo "backup: /etc/network/interfaces.bak.*"; }
verify() { echo "--- ip addr ---"; ip addr show dev "$IFACE"; echo "--- ip route ---"; ip route; echo "--- ping gateway ---"; ping -c 4 "$GATEWAY" || return 1; echo "--- ping 8.8.8.8 ---"; ping -c 4 8.8.8.8 || return 1; echo "--- ping google ---"; ping -c 4 google.com || return 1; return 0; }
if [ "$DO_STATIC" = "1" ]; then
  echo "=== PHASE 1: static fix ($STATIC_IP/24 via $GATEWAY) ==="
  backup
  ip addr del 192.168.0.2/24 dev "$IFACE" 2>/dev/null || true
  ip addr add "${STATIC_IP}/24" dev "$IFACE" 2>/dev/null || echo "(addr may already exist)"
  ip link set "$IFACE" up
  ip route replace default via "$GATEWAY" dev "$IFACE" || ip route add default via "$GATEWAY" dev "$IFACE" || true
  if [ -f /etc/network/interfaces ]; then
    echo "persisting static config to /etc/network/interfaces"
    printf 'source /etc/network/interfaces.d/*\n\nauto lo\niface lo inet loopback\n\nauto %s\niface %s inet static\n    address %s/24\n    gateway %s\n    dns-nameservers 8.8.8.8 10.0.2.2\n' "$IFACE" "$IFACE" "$STATIC_IP" "$GATEWAY" > /etc/network/interfaces
    cat /etc/network/interfaces
    (ifdown "$IFACE" && ifup "$IFACE") || systemctl restart networking || true
    ip addr del 192.168.0.2/24 dev "$IFACE" 2>/dev/null || true
    ip addr add "${STATIC_IP}/24" dev "$IFACE" 2>/dev/null || true
    ip route replace default via "$GATEWAY" dev "$IFACE" || true
  fi
  ip addr; ip route
  verify || { echo "STATIC verify FAILED — see AUDIT-GUIDE §8"; }
  echo "STATIC phase done. Audit check: timeout --signal SIGINT 1m ping google.com  (expect 0% loss)"
fi
if [ "$DO_DHCP" = "1" ]; then
  echo "=== PHASE 2: dynamic (DHCP from box $GATEWAY) ==="
  backup
  if [ -f /etc/network/interfaces ]; then
    printf 'source /etc/network/interfaces.d/*\n\nauto lo\niface lo inet loopback\n\nauto %s\niface %s inet dhcp\n' "$IFACE" "$IFACE" > /etc/network/interfaces
    cat /etc/network/interfaces
    (ifdown "$IFACE" && ifup "$IFACE") || systemctl restart networking || true
  fi
  dhclient -r "$IFACE" 2>/dev/null || true
  dhclient -v "$IFACE" || dhclient "$IFACE" || echo "dhclient failed — box DHCP may be down (see guide §8)"
  ip addr; ip route; cat /etc/resolv.conf || true
  verify || { echo "DHCP verify FAILED — see AUDIT-GUIDE §8"; }
  echo "DHCP phase done. Audit check: timeout --signal SIGINT 1m ping google.com  (expect 0% loss)"
fi
echo "[connect] network-fix.sh complete."
