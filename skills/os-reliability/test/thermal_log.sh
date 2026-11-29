#!/usr/bin/env bash
# Log CPU clock, package temperature and throttle counters once a second (no root needed).
#   ./thermal_log.sh 600            log for 10 min (run it during a real session, in the body shell)
#   LOAD=1 ./thermal_log.sh 120     also load every core for the duration (bench test; ends by itself)
# Output: one line per second, and a summary. Watch for: package temperature near TjMax (~100-110 °C on Intel),
# the clock falling under load, and throttle counters that increase.
set -u
SECS=${1:-120}
Z=$(for z in /sys/class/thermal/thermal_zone*; do [ "$(cat "$z/type" 2>/dev/null)" = x86_pkg_temp ] && echo "$z"; done | head -1)
[ -n "$Z" ] || Z=$(ls -d /sys/class/thermal/thermal_zone* | head -1)
thr() { cat /sys/devices/system/cpu/cpu*/thermal_throttle/package_throttle_count 2>/dev/null | sort -n | tail -1; }
echo "zone $(cat $Z/type), governor $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null), max $(( $(cat /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq) / 1000 )) MHz, throttle count $(thr)"
if [ "${LOAD:-0}" = 1 ]; then for i in $(seq "$(nproc)"); do timeout "$((SECS + 2))" sh -c 'while :; do :; done' & done; fi
T0=$(thr); maxT=0; minF=999999
for s in $(seq 1 "$SECS"); do
  f=$(awk '{s+=$1} END {printf "%.0f", s/NR/1000}' /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq)
  t=$(( $(cat "$Z/temp") / 1000 ))
  [ "$t" -gt "$maxT" ] && maxT=$t; [ "$f" -lt "$minF" ] && minF=$f
  echo "t=${s}s clock_avg=${f}MHz pkg=${t}C"
  sleep 1
done
wait 2>/dev/null
echo "summary: max package ${maxT} C, lowest average clock ${minF} MHz, package throttle events +$(( $(thr) - T0 ))"
