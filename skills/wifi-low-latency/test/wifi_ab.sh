#!/usr/bin/env bash
# WiFi power save A/B test: ping latency with power save OFF, then ON, then OFF again, on this computer's WiFi.
#   sudo ./wifi_ab.sh [TARGET] [SECONDS]
#     TARGET   default: the WiFi's default gateway (router). Use the laptop's address to measure the car<->laptop link.
#     SECONDS  per mode (default 40): 2/3 sparse traffic (every 0.2 s: the chip has time to sleep), 1/3 dense (every 20 ms).
# Restores the original setting at the end. Changes only the interface power save (iw / iwconfig), never the driver
# module option (that needs a module reload; see SKILL.md §2). Output: a table, and per-packet times in ./wifi_ab_out/.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run with sudo (changing power save needs root)"; exit 1; }
IF=$(for i in /sys/class/net/*; do [ -d "$i/wireless" ] && basename "$i"; done | head -1)
[ -n "$IF" ] || { echo "no WiFi interface"; exit 1; }
TARGET=${1:-$(ip route | awk -v d="$IF" '$1=="default" && $5==d {print $3; exit}')}
SECS=${2:-40}
[ -n "$TARGET" ] || { echo "no target: pass an address"; exit 1; }
if command -v iw >/dev/null; then
  get_ps() { iw dev "$IF" get power_save | awk '{print $NF}'; }
  set_ps() { iw dev "$IF" set power_save "$1"; }
elif command -v iwconfig >/dev/null; then
  get_ps() { iwconfig "$IF" | grep -o 'Power Management:[a-z]*' | cut -d: -f2; }
  set_ps() { iwconfig "$IF" power "$1"; }
else echo "install iw (apt install iw)"; exit 1; fi
ORIG=$(get_ps); trap 'set_ps "$ORIG"; echo "power save restored: $(get_ps)"' EXIT
OUT=./wifi_ab_out; mkdir -p "$OUT"
DRV=$(basename "$(readlink -f /sys/class/net/$IF/device/driver)")
MODPS=$(cat /sys/module/iwlwifi/parameters/power_save 2>/dev/null || echo n/a)
echo "interface $IF ($DRV, iwlwifi power_save=$MODPS), target $TARGET, $SECS s per mode, original: $ORIG"
printf '%-12s %-7s %6s %7s %7s %7s %7s %6s\n' mode traffic sent p50_ms p95_ms p99_ms max_ms loss%
k=0
for mode in off on off; do
  k=$((k+1)); set_ps "$mode"; sleep 3
  for spec in "sparse 0.2 $((SECS*2/3*5))" "dense 0.02 $((SECS/3*50))"; do
    set -- $spec; traffic=$1; iv=$2; n=$3
    f="$OUT/${k}_${mode}_${traffic}.txt"
    ping -i "$iv" -c "$n" -W 1 "$TARGET" 2>/dev/null | sed -n 's/.*icmp_seq=\([0-9]*\).*time=\([0-9.]*\).*/\1 \2/p' > "$f" || true
    python3 - "$f" "$n" "$mode" "$traffic" "$(get_ps)" <<'EOF'
import sys
f, n, mode, traffic, now = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4], sys.argv[5]
t = sorted(float(l.split()[1]) for l in open(f) if l.strip())
p = lambda q: t[min(len(t) - 1, int(q * len(t)))] if t else float("nan")
print(f"{mode + ' (' + now + ')':12s} {traffic:7s} {n:6d} {p(.5):7.2f} {p(.95):7.2f} {p(.99):7.2f} {max(t) if t else float('nan'):7.2f} {100*(1-len(t)/n):6.1f}")
EOF
  done
done
