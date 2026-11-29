---
name: wifi-low-latency
description: Make the car's WiFi fast and steady (power save off in NetworkManager and in the Intel driver, Bluetooth off, fixed addresses by DHCP reservation) and set up wired sensor links (lidar Ethernet) so they never become the default route. Use for laggy or spiky ping, telemetry stalls, or a lidar link that steals the route.
---

# WiFi with low latency, and wired sensor links

## Why

With power saving on, the WiFi chip sleeps between packets and takes tens to hundreds of ms to wake. Measured on our
NUC (Intel AX211) from a laptop: **ping max 39 ms → 8.8 ms (NetworkManager power save off) → 3 ms (driver power save
off too)**. Do it on the car **and** on the laptop that watches it.

## 1. NetworkManager power save off (any chip)

```bash
printf '[connection]\nwifi.powersave = 2\n' | sudo tee /etc/NetworkManager/conf.d/wifi-powersave-off.conf
grep -rn powersave /etc/NetworkManager/conf.d/          # 2 = disable, 3 = enable: remove any file that sets 3
sudo systemctl restart NetworkManager                   # drops WiFi for a few seconds: warn the user
```

Ubuntu ships `default-wifi-powersave-on.conf` (`wifi.powersave = 3`). Our file wins only because of its name order;
delete or rename the shipped one so the intent is clear.

## 2. Intel driver power save off (`iwlwifi`; the decisive one)

```bash
lspci -k | grep -iA3 net            # "Kernel driver in use: iwlwifi" → Intel
uname -r
```

`/etc/modprobe.d/iwlwifi.conf` ([example](examples/iwlwifi.conf)):

```
options iwlwifi power_save=0
options iwlmvm power_scheme=1      # kernels before 6.17
# options iwlmld power_scheme=1    # 6.17 and newer use iwlmld for new chips: check `lsmod | grep iwlm`
```

Apply with a reboot (or `sudo modprobe -r iwlmvm iwlwifi && sudo modprobe iwlwifi`, which drops WiFi).
Realtek/MediaTek chips have their own module options; look them up for the chip, or rely on step 1.

## 3. Optional, measured on our car

- **Bluetooth off** when not used: Intel WiFi+BT combo chips share the antenna. `sudo rfkill block bluetooth`
  (persist with `sudo systemctl disable --now bluetooth` or a dispatcher script).
- **Faster TCP retransmit on the WiFi subnet** for telemetry over TCP: `ip route replace <subnet> dev <wifi-if> ... rto_min 50ms`
  from a NetworkManager dispatcher script ([example](examples/99-wifi-tune)).
- **Regulatory domain** (`sudo apt install iw; iw reg get`; set your country with `sudo iw reg set KR`; persist with
  `options cfg80211 ieee80211_regdom=KR` in `/etc/modprobe.d/`): unset ("country 00") = fewer 5 GHz channels, and an
  access point (hotspot) on 5 GHz may refuse to start.
- MAC randomization during scans can confuse some routers and reservations:
  `[device]\nwifi.scan-rand-mac-address=no` in `NetworkManager.conf`. Put keys in the **right section**:
  NetworkManager ignores misplaced keys silently except for a warning in `journalctl -u NetworkManager`.

## 4. Fixed addresses

Reserve an address per car and laptop in the router (DHCP reservation by MAC: `ip link` shows it). Then the car's
address never changes, and nothing on the car needs a static WiFi config. At an event you do not control the router:
use the car's hotspot (`hotspot-fallback`) or discovery by broadcast (`viewer-isolation`).

## 5. Wired sensor links (lidar over Ethernet)

A lidar link is a private /24 with no gateway. It must never become the default route.

```bash
IF=enx001122334455     # the adapter: `ip -br link`; USB adapters get MAC-based names
nmcli connection add type ethernet ifname "$IF" con-name lidar-link \
  ipv4.method manual ipv4.addresses 192.168.0.20/24 ipv4.never-default yes ipv6.method disabled \
  connection.autoconnect yes
```

Use the lidar's subnet: Hokuyo factory default 192.168.0.10 (host e.g. .20); Livox Mid-360 192.168.1.1xx (host
192.168.1.5 or what its config file says). If the adapter changes, the profile bound to the interface name stops
matching: bind with `802-3-ethernet.mac-address` instead, or rename the adapter in the log.

## Check

```bash
iw dev <wifi-if> get power_save      # off   (or: iwconfig <if> | grep Power)
cat /sys/module/iwlwifi/parameters/power_save   # N
ping -c 200 -i 0.05 <car>            # from the laptop: max < 10 ms on an idle network
ip route                             # only the WiFi (or the uplink) has "default"
```

## Test: power save on vs off

[test/wifi_ab.sh](test/wifi_ab.sh) (sudo, ~2 min, WiFi stays connected): pings the router (or an address you give)
with power save **off → on → off**, each with sparse traffic (every 0.2 s: the chip has time to sleep) and dense
traffic (every 20 ms), and restores the original setting. It switches only the interface setting (`iw`/`iwconfig`);
the driver option of §2 needs a module reload and stays as it is.

```bash
sudo ./test/wifi_ab.sh                 # target: the WiFi's default gateway
sudo ./test/wifi_ab.sh <laptop-ip> 60  # the car <-> laptop link, 60 s per mode
```

Measured by UNICORN Racing on a NUC (Intel AX211) from a laptop: ping max 39 ms with power save on, 8.8 ms with
NetworkManager power save off, 3 ms with the Intel driver power save off too.

### Measured on our car (unicorn3, Intel AX211, 2026-11-29, one run)

The Intel driver option (§2) stayed off; the test switched only the interface power save. Ping to the router:

| power save | every 20 ms: p50 / p99 / max | every 200 ms: p50 / p99 / max |
|---|---|---|
| off | 1.13 / 2.76 / 9.2 ms | 1.13 / 2.17 / 2.8 ms |
| **on** | 1.15 / **11.4 / 53.4 ms** | 1.20 / 2.39 / 2.4 ms |
| off again | 1.13 / 2.13 / 2.6 ms | 1.11 / 1.82 / 3.1 ms |

![WiFi power save on vs off](results/2026-11-29-unicorn3/wifi-ab.gif)

The median does not move; the **tail** does: with power save on, a burst of 20-53 ms round trips appeared under
steady traffic, the kind of stall that delays a telemetry frame or a remote command. No packet was lost. With the
driver option on as well (the Ubuntu default), the team measured ping max 39 ms (see above). Raw data:
[results/2026-11-29-unicorn3/](results/2026-11-29-unicorn3/).
