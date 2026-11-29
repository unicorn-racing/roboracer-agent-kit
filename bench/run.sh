#!/usr/bin/env bash
# DDS benchmark: the same ROS 2 graphs on different RMWs, each run in a fresh container on an isolated network.
#   ./run.sh                                   all cases x (fastdds, cyclone, cyclone-local), 1 repeat
#   ./run.sh "small large" "fastdds cyclone"   chosen cases and RMWs
#   REPEAT=3 DUR=20 CPUS=0-7 ./run.sh          repeats, seconds per run, CPU cores to use (like a car's computer)
# Needs only Docker. Output: out/<time>/results.jsonl and results.md (the table).
set -euo pipefail
cd "$(dirname "$0")"
IMG=${IMG:-roboracer-bench:jazzy}; DUR=${DUR:-20}; REPEAT=${REPEAT:-1}
OUT=${OUT:-$PWD/out/$(date +%Y%m%d-%H%M%S)}
CASES=${1:-small medium large xlarge bigmsg}; RMWS=${2:-fastdds cyclone cyclone-local}
echo "[bench] building $IMG"; docker build -q -t "$IMG" . >/dev/null
docker network inspect dds-bench >/dev/null 2>&1 || docker network create --internal dds-bench >/dev/null   # no route out: the lab/car network never sees this traffic
mkdir -p "$OUT"
{ echo "host: $(nproc) CPUs · $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | xargs)"; echo "cpuset: ${CPUS:-all} · duration ${DUR}s · repeats $REPEAT · $(date -I)"; } > "$OUT/machine.txt"
for rep in $(seq 1 "$REPEAT"); do
  for c in $CASES; do
    for r in $RMWS; do
      case $r in
        fastdds)       env=(-e RMW_IMPLEMENTATION=rmw_fastrtps_cpp) ;;
        fastdds-local) env=(-e RMW_IMPLEMENTATION=rmw_fastrtps_cpp -e ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST) ;;
        cyclone)       env=(-e RMW_IMPLEMENTATION=rmw_cyclonedds_cpp) ;;
        cyclone-local) env=(-e RMW_IMPLEMENTATION=rmw_cyclonedds_cpp -e CYCLONEDDS_URI=file:///bench/cyclonedds-local.xml) ;;
        *) echo "unknown RMW $r"; exit 1 ;;
      esac
      docker run --rm --network dds-bench --shm-size=2g --memory="${MEM:-12g}" ${CPUS:+--cpuset-cpus=$CPUS} \
        "${env[@]}" -e ROS_DOMAIN_ID=42 -v "$OUT:/out" "$IMG" \
        python3 /bench/orchestrate.py --case "$c" --rmw "$r" --duration "$DUR" ${BEST_EFFORT:+--best-effort}
    done
  done
done
docker run --rm -v "$OUT:/out" "$IMG" python3 /bench/table.py /out/results.jsonl | tee "$OUT/results.md"
cat "$OUT/machine.txt"
