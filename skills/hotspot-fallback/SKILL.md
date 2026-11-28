---
name: hotspot-fallback
description: Make the car reachable anywhere without a monitor or keyboard - it joins the team's known WiFi, and when none is in range it opens its own WiFi hotspot (NetworkManager), returning to the known WiFi when no laptop is using the hotspot. Includes the first-boot quick start. Use when setting up a new car, going to an event, or when "I can't find the car on the network".
---

# Known WiFi, else the car's own hotspot

## Why

At a track the router is not yours, and you never want to plug a monitor into a car. With this, the car is always
reachable: on the known WiFi when it is in range, otherwise on its own hotspot (the car is `10.42.0.1`).

## Behaviour of the example (`examples/ur-netpilot`, a ~100-line shell script + systemd service)

- Known WiFi in range → join it (the preferred one has `autoconnect-priority 100`, the others 0).
- No known WiFi after **10 s** (or after **30 s** when one is visible but joining fails) → open the hotspot
  (profile `ur-hotspot`, named after the hostname, 2.4 GHz by default for compatibility, WPA2, random password).
- On the hotspot with **no laptop connected**, rescan every **2 min** and go back to the best known WiFi.
  With a laptop connected it never switches (you would lose the car).
- `ur-netpilot test 180`: hotspot for 3 min, then back by itself. Safe to try remotely.
- The password is generated at install and kept in `/etc/ur-netpilot/hotspot.psk` (root only, never in a repo):
  `sudo ur-netpilot password`. Preferred WiFi: `sudo ur-netpilot router SSID [PASSWORD]`.

```bash
sudo ./examples/install.sh [HOTSPOT_SSID] [ROUTER_SSID] [bg|a]   # defaults: hostname, the WiFi in use now, bg
systemctl status ur-netpilot; journalctl -u ur-netpilot -f
sudo ./examples/uninstall.sh
```

Timings are in `/etc/ur-netpilot/netpilot.conf` (`FAST=10 WAIT=30 RESCAN=120`).

## Quick start with a brand-new car

1. Install netpilot once (keyboard and monitor, or Ethernet, for the last time).
2. Power the car anywhere. Within ~10 s it opens the hotspot named after the car.
3. Join it from the laptop, `ssh <user>@10.42.0.1`.
4. Tell it the venue WiFi: `sudo ur-netpilot router "<venue-ssid>" "<password>"`. It moves there when you disconnect
   from the hotspot, or at the next boot.

## Plain NetworkManager, if you do not want the script

```bash
nmcli connection add type wifi ifname <wifi-if> con-name car-hotspot autoconnect no ssid <car-name> \
  802-11-wireless.mode ap 802-11-wireless.band bg ipv4.method shared ipv4.addresses 10.42.0.1/24 \
  ipv6.method disabled wifi-sec.key-mgmt wpa-psk wifi-sec.psk "<8+ chars>"
nmcli connection up car-hotspot            # manual; the script adds the "only when no known WiFi" logic
```

## Check

- `sudo ur-netpilot test 120` while connected through the router: the car's hotspot appears, then the car returns.
- Power the car where no known WiFi exists: the hotspot is up within ~15 s; `ssh` to 10.42.0.1 works.

## Pitfalls

- Doing this over SSH through the WiFi you are changing cuts your session. Use `test N`, which comes back by itself.
- 5 GHz hotspots need a correct regulatory domain (`wifi-low-latency`); 2.4 GHz works everywhere but is crowded at
  events. Many WiFi chips cannot be a client and an access point at the same time: the car is one or the other.
- Duplicate saved profiles with the same SSID confuse priority: keep one profile per SSID (`nmcli connection show`).
- `ipv4.method shared` runs a DHCP server for laptops; the car stays `10.42.0.1`.
