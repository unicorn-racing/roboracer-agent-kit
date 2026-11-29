#!/usr/bin/env bash
# What does `ros2 bag record` cost the running stack? A car-like graph (orchestrate.py case "car") with and without
# recording everything (MCAP, MCAP + zstd, MCAP without the point cloud, SQLite). Reports the latency of /scan and
# /drive, the recorder's CPU and the bag size.
#   ./record_cost.sh            CycloneDDS loopback config, 4 cores, 20 s x 2 repeats, ~4 min
set -euo pipefail
cd "$(dirname "$0")"
IMG=${IMG:-roboracer-bench:jazzy}; DUR=${DUR:-20}; REPEAT=${REPEAT:-2}; CPUS=${CPUS:-0-3}
OUT=${OUT:-$PWD/out/record-$(date +%Y%m%d-%H%M%S)}; mkdir -p "$OUT"
MODES=${MODES:-none mcap mcap-zstd mcap-nocloud sqlite3}
docker build -q -t "$IMG" . >/dev/null
docker network inspect dds-bench >/dev/null 2>&1 || docker network create --internal dds-bench >/dev/null
for rep in $(seq 1 "$REPEAT"); do
  for m in $MODES; do
    docker run --rm --network dds-bench --shm-size=2g --cpuset-cpus="$CPUS" -e RMW_IMPLEMENTATION=rmw_cyclonedds_cpp \
      -e CYCLONEDDS_URI=file:///bench/cyclonedds-local.xml -e ROS_DOMAIN_ID=45 -v "$OUT:/out" "$IMG" \
      python3 /bench/orchestrate.py --case car --rmw cyclone-local --duration "$DUR" --record "$m"
  done
done
echo "results: $OUT/results.jsonl"
