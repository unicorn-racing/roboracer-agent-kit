---
name: docker-car-container
description: Run the car's ROS 2 stack in a Docker container that still sees serial devices, the gamepad and devices plugged in later (battery swap), with host networking, restart at boot, and no --privileged. Use when moving a car from host-installed ROS or conda to Docker, or when a container cannot open /dev/VESC, /dev/input/js0, or loses a device after a battery change.
---

# The car's ROS in a container

## Why a container

The host stays a plain Ubuntu (network, udev, Docker). ROS, drivers and the stack are one image that is the same on
every car and on the laptop, built once, pinned. We moved away from host conda environments (RoboStack) once nothing
on the laptop needed ROS anymore.

## Devices: bind /dev, allow by class, not `--device`

`--device /dev/ttyACM1` is resolved when the container starts. Pull the battery, the VESC re-enumerates, and the
container has a dead file. Instead bind all of `/dev` and allow the device **classes** in the cgroup:

| Class | Major | For |
|---|---|---|
| USB CDC serial `ttyACM*` | 166 | VESC, MicroStrain |
| USB serial `ttyUSB*` | 188 | FTDI / CP210x adapters |
| input `js*`, `event*` | 13 | gamepad (`joy_node`) |
| raw USB `bus/usb` | 189 | HID gadgets (blink(1)), libusb devices |

```bash
# /run/udev: joy_node (SDL) and other libudev users then see devices plugged in later
docker run ... -v /dev:/dev \
  --device-cgroup-rule='c 166:* rmw' --device-cgroup-rule='c 188:* rmw' --device-cgroup-rule='c 13:* rmw' \
  -v /run/udev:/run/udev:ro \
  --group-add $(getent group input | cut -d: -f3) --group-add $(getent group dialout | cut -d: -f3) \
  --user $(id -u):$(id -g) ...
```

The `--group-add` lines matter: `/dev/input/js0` is `root:input 0660`. Our container saw the gamepad but `joy_node`
published nothing until the container user joined the host's `input` group (the group **number** from the host).

## Network and lifetime

- `--network host --ipc host`: DDS discovery and shared memory work as on the host; the car's ports are the host's.
- `--restart unless-stopped` + `--init`: up again after a reboot or a crash; `docker stop` keeps it stopped.
- No `--privileged`: it hides missing permissions until the day you need to know which one is missing.

Full example: [examples/run-car-container.sh](examples/run-car-container.sh).

## The image

- `FROM` a ROS 2 base (`ros:jazzy-ros-base` or your build image), `apt-get install ros-jazzy-<driver>` where a package
  exists (urg_node, microstrain_inertial_driver, joy, pointcloud_to_laserscan, ...).
- Drivers from source (Livox SDK2 + livox_ros_driver2, VESC): **pin the commit** (`git checkout <sha>`) and write the
  versions to a file in the image. An unpinned `master` broke a build mid-season.
- Livox ROS 2 driver on Jazzy: copy `package_ROS2.xml` to `package.xml` and build with
  `-DROS_EDITION=ROS2 -DDISTRO_ROS=jazzy` (without `DISTRO_ROS` CMake fails with NOTFOUND variables).
- The stack's source as a mounted folder (fast edits) or `COPY` (frozen release); both work.

## Check

```bash
docker exec <c> ls -l /dev/VESC /dev/IMU /dev/input/js0      # visible
docker exec <c> id                                           # includes the input and dialout gids
# pull and reinsert the battery / replug the pad: the node reconnects without restarting the container
docker inspect -f '{{.HostConfig.RestartPolicy.Name}} {{.HostConfig.DeviceCgroupRules}}' <c>
```
