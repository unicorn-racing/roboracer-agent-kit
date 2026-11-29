#!/usr/bin/env bash
# car-check.sh — read-only check of a RoboRacer car computer against this kit. No sudo, changes nothing.
# Prints PASS / WARN / FAIL / SKIP per item with the skill to read; exit code = number of FAILs.
#
#   ./car-check.sh                                   # host checks
#   CHECK_DEVICES="/dev/VESC /dev/IMU" ./car-check.sh
#   CHECK_CONTAINER=car-stack ./car-check.sh         # also the stack container
#   CHECK_TOPICS="/scan:10 /imu/data:100 /vesc/sensors/core:50" \
#   CHECK_ROS_EXEC="docker exec car-stack bash -lc" ./car-check.sh   # also topic rates (min Hz)
#
# A WARN is a recommendation of the kit that this car does not follow; decide and write it in ~/CAR_SETUP_LOG.md.
set -u
CHECK_DEVICES="${CHECK_DEVICES:-/dev/VESC}"
P=0; W=0; F=0
pass() { printf '  \033[32mPASS\033[0m  %s\n' "$1"; P=$((P+1)); }
warn() { printf '  \033[33mWARN\033[0m  %s  → %s\n' "$1" "$2"; W=$((W+1)); }
fail() { printf '  \033[31mFAIL\033[0m  %s  → %s\n' "$1" "$2"; F=$((F+1)); }
skip() { printf '  SKIP  %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }
section() { printf '\n== %s\n' "$1"; }

section "USB devices (usb-devices-udev)"
for d in $CHECK_DEVICES; do
  if [ -e "$d" ]; then
    t=$(readlink -f "$d")
    if [ -r "$t" ] && [ -w "$t" ]; then pass "$d -> $t, read/write for $(id -un)"
    else fail "$d -> $t is not read/write for $(id -un)" "udev MODE or dialout group"; fi
  else
    fail "$d missing (device unplugged, unpowered, or no udev rule)" "usb-devices-udev"
  fi
done
ls /etc/udev/rules.d/*.rules >/dev/null 2>&1 && pass "custom udev rules: $(ls /etc/udev/rules.d/ | grep -v '^70-snap' | tr '\n' ' ')" \
  || warn "no custom udev rules" "usb-devices-udev"
if ls /dev/ttyACM* >/dev/null 2>&1; then
  for t in /dev/ttyACM*; do
    named=$(find /dev -maxdepth 1 -type l -lname "$(basename "$t")" 2>/dev/null | tr '\n' ' ')
    [ -n "$named" ] && pass "$t has a stable name: $named" || warn "$t has no stable name (only by-id)" "usb-devices-udev"
  done
fi

section "WiFi (wifi-low-latency)"
WIF=$(ls /sys/class/net | while read -r i; do [ -d /sys/class/net/$i/wireless ] && echo "$i"; done | head -1)
if [ -z "$WIF" ]; then skip "no WiFi interface"; else
  drv=$(basename "$(readlink -f /sys/class/net/$WIF/device/driver)" 2>/dev/null)
  echo "  interface $WIF, driver $drv"
  if have iw; then
    ps=$(iw dev "$WIF" get power_save 2>/dev/null | awk '{print $NF}')
  elif have iwconfig; then
    ps=$(iwconfig "$WIF" 2>/dev/null | grep -o 'Power Management:[a-z]*' | cut -d: -f2)
  fi
  case "${ps:-}" in off) pass "power save off now ($WIF)";; on) fail "power save ON ($WIF)" "wifi-low-latency §1-2";; *) warn "cannot read power save (install iw)" "wifi-low-latency";; esac
  nm=$(cat /etc/NetworkManager/conf.d/*.conf 2>/dev/null | grep -E '^\s*wifi.powersave' | tail -1 | tr -d ' ')
  n_on=$(grep -lE '^\s*wifi.powersave\s*=\s*3' /etc/NetworkManager/conf.d/*.conf 2>/dev/null | wc -l)
  [ "$nm" = "wifi.powersave=2" ] && pass "NetworkManager wifi.powersave = 2 (persistent)" || fail "NetworkManager powersave setting: '${nm:-none}'" "wifi-low-latency §1"
  [ "$n_on" -gt 0 ] && warn "a conf.d file still sets powersave = 3 (wins or loses by file order)" "wifi-low-latency §1"
  if [ "$drv" = iwlwifi ]; then
    v=$(cat /sys/module/iwlwifi/parameters/power_save 2>/dev/null)
    [ "$v" = N ] && pass "iwlwifi power_save=N" || fail "iwlwifi power_save=${v:-?}" "wifi-low-latency §2"
  fi
  have iw && { r=$(iw reg get 2>/dev/null | awk '/^global/{g=1} g&&/country/{print $2; exit}'); [ "${r%:}" = 00 ] && warn "regulatory domain unset (00)" "wifi-low-latency §3" || pass "regulatory domain ${r%:}"; }
fi
nd=$(ip route | grep -c '^default')
[ "$nd" -ge 1 ] && echo "  default routes: $(ip route | grep '^default' | awk '{print $5}' | tr '\n' ' ')"
ip route | grep '^default' | grep -qE 'dev (en|eth)[^ ]* .*192\.168\.[01]\.' && warn "a default route on a sensor link" "wifi-low-latency §5"

section "Hotspot fallback (hotspot-fallback)"
if systemctl list-unit-files 2>/dev/null | grep -q '^ur-netpilot'; then
  systemctl is-active --quiet ur-netpilot && pass "ur-netpilot active" || fail "ur-netpilot installed but not active" "hotspot-fallback"
elif nmcli -t -f TYPE,NAME connection show 2>/dev/null | grep -q wireless; then
  nmcli -g 802-11-wireless.mode connection show 2>/dev/null >/dev/null
  if nmcli -t -f NAME connection show | while read -r c; do [ "$(nmcli -g 802-11-wireless.mode connection show "$c" 2>/dev/null)" = ap ] && echo y; done | grep -q y; then
    warn "a hotspot profile exists but no automatic fallback service" "hotspot-fallback"
  else warn "no hotspot fallback" "hotspot-fallback"; fi
fi

section "OS (os-reliability)"
s=$(systemctl is-enabled suspend.target 2>/dev/null); [ "$s" = masked ] && pass "suspend masked" || warn "suspend.target is '$s' (not masked)" "os-reliability"
g=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)
pp=$(have powerprofilesctl && powerprofilesctl get 2>/dev/null)
{ [ "$g" = performance ] || [ "$pp" = performance ]; } && pass "CPU performance (${pp:-$g})" || warn "CPU governor '$g'${pp:+, profile $pp}" "os-reliability"
a=$(cat /sys/module/usbcore/parameters/autosuspend 2>/dev/null)
if [ "$a" = -1 ]; then pass "USB autosuspend off (global)"; else
  auto=$(for c in /sys/bus/usb/devices/*/power/control; do cat "$c"; done 2>/dev/null | grep -c auto)
  warn "USB autosuspend ${a}s globally, $auto devices on 'auto'" "os-reliability"; fi
systemctl is-enabled --quiet unattended-upgrades 2>/dev/null && { apt-mark showhold 2>/dev/null | grep -q linux-image && pass "unattended upgrades on, kernel held" || warn "unattended upgrades can change the kernel" "os-reliability"; } || pass "unattended upgrades off"
[ -f /var/run/reboot-required ] && warn "reboot required (pending update)" "os-reliability"
if have dkms; then dkms status 2>/dev/null | grep -q "$(uname -r).*installed" && pass "DKMS modules built for $(uname -r)" || { dkms status 2>/dev/null | grep -q . && warn "DKMS modules not built for $(uname -r)" "gamepad-xbox"; }; fi
if have docker; then
  grep -q max-size /etc/docker/daemon.json 2>/dev/null && pass "docker log rotation" || warn "docker logs unlimited (no daemon.json max-size)" "os-reliability"
fi
grep -rqsE '^\s*SystemMaxUse' /etc/systemd/journald.conf /etc/systemd/journald.conf.d/ && pass "journald capped" || warn "journald size not capped" "os-reliability"
pa=$(grep -rhsiE '^\s*PasswordAuthentication' /etc/ssh/sshd_config.d/ /etc/ssh/sshd_config | head -1 | awk '{print tolower($2)}')
[ "$pa" = no ] && pass "SSH keys only" || warn "SSH password login allowed" "os-reliability"
timedatectl 2>/dev/null | grep -q 'synchronized: yes' && pass "clock synchronized" || warn "clock not synchronized" "os-reliability"
tc=$(cat /sys/devices/system/cpu/cpu*/thermal_throttle/package_throttle_count 2>/dev/null | sort -n | tail -1)
if [ -n "$tc" ]; then [ "$tc" -gt 0 ] && warn "CPU package thermal throttling happened $tc times since boot" "os-reliability (heat; test/thermal_log.sh)" || pass "no thermal throttling since boot"; fi

section "DDS kernel buffers (ros2-dds-qos)"
rm=$(sysctl -n net.core.rmem_max 2>/dev/null)
[ "${rm:-0}" -ge 10485760 ] && pass "rmem_max $rm" || warn "rmem_max ${rm:-?} < 10 MB" "ros2-dds-qos §2"
ft=$(sysctl -n net.ipv4.ipfrag_time 2>/dev/null); [ "${ft:-30}" -le 3 ] && pass "ipfrag_time $ft" || warn "ipfrag_time ${ft:-?} (3 recommended)" "ros2-dds-qos §2"

section "Gamepad (gamepad-xbox)"
if lsusb 2>/dev/null | grep -qi '045e:02'; then
  lsmod | grep -q xone && pass "xone driver loaded (Xbox dongle present)" || fail "Xbox dongle present, xone not loaded" "gamepad-xbox"
  lsmod | grep -q '^xpad' && warn "xpad loaded next to xone" "gamepad-xbox"
  ls /dev/input/js* >/dev/null 2>&1 && pass "pad connected: $(ls /dev/input/js* | tr '\n' ' ')" || warn "no /dev/input/js* (pad off or not paired)" "gamepad-xbox"
else skip "no Xbox dongle"; fi

if [ -n "${CHECK_CONTAINER:-}" ]; then
  section "Container $CHECK_CONTAINER (docker-car-container)"
  if [ "$(docker inspect -f '{{.State.Running}}' "$CHECK_CONTAINER" 2>/dev/null)" = true ]; then
    pass "running"
    rp=$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$CHECK_CONTAINER"); case "$rp" in unless-stopped|always) pass "restart policy $rp";; *) warn "restart policy '$rp'" "docker-car-container";; esac
    nm=$(docker inspect -f '{{.HostConfig.NetworkMode}}' "$CHECK_CONTAINER"); [ "$nm" = host ] && pass "host network" || warn "network '$nm'" "docker-car-container"
    pv=$(docker inspect -f '{{.HostConfig.Privileged}}' "$CHECK_CONTAINER"); [ "$pv" = false ] && pass "not privileged" || warn "privileged" "docker-car-container"
    for d in $CHECK_DEVICES; do docker exec "$CHECK_CONTAINER" test -r "$d" -a -w "$d" 2>/dev/null && pass "$d usable inside" || fail "$d not usable inside the container" "docker-car-container"; done
    if ls /dev/input/js* >/dev/null 2>&1; then
      docker exec "$CHECK_CONTAINER" sh -c 'test -r /dev/input/js0' && pass "gamepad readable inside" || fail "gamepad not readable inside (input group?)" "docker-car-container"
    fi
  else fail "container $CHECK_CONTAINER not running" "docker-car-container"; fi
fi

if [ -n "${CHECK_TOPICS:-}" ]; then
  section "Topic rates (bench-test-safety, lidar-imu-setup)"
  RX="${CHECK_ROS_EXEC:-bash -lc}"
  for tr in $CHECK_TOPICS; do
    t=${tr%%:*}; min=${tr##*:}
    hz=$($RX "timeout 6 ros2 topic hz $t 2>/dev/null | grep -m1 'average rate' | awk '{print \$3}'" 2>/dev/null)
    if [ -z "$hz" ]; then fail "$t: no messages" "the skill of that sensor"
    elif awk -v h="$hz" -v m="$min" 'BEGIN{exit !(h>=0.8*m)}'; then pass "$t $hz Hz (want ≥ $min)"
    else fail "$t $hz Hz (want ≥ $min)" "the skill of that sensor"; fi
  done
fi

printf '\n%d PASS, %d WARN, %d FAIL\n' "$P" "$W" "$F"
exit "$F"
