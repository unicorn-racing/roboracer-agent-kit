#!/usr/bin/env bash
# Starts the car's long-lived ROS 2 container (example; adapt IMAGE, the mounted folder and the command).
# It comes back after every reboot (restart policy) and sees devices plugged in later (battery swap, gamepad).
set -euo pipefail
IMAGE="${IMAGE:-my-car:jazzy}"
NAME="${NAME:-car-stack}"
WORK="${WORK:-$HOME/car_ws}"                 # the stack's folder on the host, mounted at /work
GROUPS_ADD=()
for g in input dialout; do gid=$(getent group "$g" | cut -d: -f3); [ -n "$gid" ] && GROUPS_ADD+=(--group-add "$gid"); done

docker rm -f "$NAME" >/dev/null 2>&1 || true
docker run -d --name "$NAME" --restart unless-stopped --init \
  --network host --ipc host \
  --user "$(id -u):$(id -g)" -e HOME=/tmp \
  -v /dev:/dev \
  --device-cgroup-rule='c 166:* rmw' --device-cgroup-rule='c 188:* rmw' --device-cgroup-rule='c 13:* rmw' \
  -v /run/udev:/run/udev:ro \
  "${GROUPS_ADD[@]}" \
  -e ROS_DOMAIN_ID="${ROS_DOMAIN_ID:-1}" \
  -e RMW_IMPLEMENTATION=rmw_cyclonedds_cpp \
  -e CYCLONEDDS_URI=file:///work/cyclonedds-local.xml \
  -v "$WORK:/work" -w /work \
  "$IMAGE" sleep infinity
echo "started $NAME; run nodes with: docker exec -it $NAME bash"
