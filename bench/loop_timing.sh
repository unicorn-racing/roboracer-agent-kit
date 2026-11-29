#!/usr/bin/env bash
# Control loop timing: a 100 Hz timer (the controller) in C++ and in Python, alone, next to 30 ms of CPU work at 10 Hz
# in the same node (single-threaded vs multi-threaded executor with callback groups), and on a fully loaded CPU with
# and without real-time priority (SCHED_FIFO). Prints how far each tick is from 10 ms.
#   ./loop_timing.sh                 4 CPU cores (CPUS=0-3), 20 s per scenario, ~3.5 min
# Needs Docker. The SCHED_FIFO scenario gives its container SYS_NICE (inside the container only).
set -euo pipefail
cd "$(dirname "$0")"
IMG=${IMG:-roboracer-bench:jazzy}; DUR=${DUR:-20}; CPUS=${CPUS:-0-3}
OUT=${OUT:-$PWD/out/loop-$(date +%Y%m%d-%H%M%S)}; mkdir -p "$OUT"
docker build -q -t "$IMG" . >/dev/null
CPP=/ws/install/rr_bench/lib/rr_bench/loop_bench; PY="python3 /bench/loop_bench.py"
N=$(( $(echo "$CPUS" | awk -F- '{print ($2==""?1:$2-$1+1)}') * 2 ))      # load: 2 busy processes per core
LOAD="for i in \$(seq $N); do yes > /dev/null & done;"
run() {  # label, extra docker args, command
  docker run --rm --network none --cpuset-cpus="$CPUS" $2 -v "$OUT:/out" "$IMG" bash -c "$3 --hz 100 --duration $DUR --out /out/r.json; pkill yes || true" >/dev/null 2>&1
  docker run --rm -i -v "$OUT:/out" "$IMG" python3 - "$1" <<'PY' | tee -a "$OUT/loop.txt"
import json, sys
d = json.load(open("/out/r.json")); d["case"] = sys.argv[1]
open("/out/loop.jsonl", "a").write(json.dumps(d) + "\n")
print(f"{d['case']:52s} p50 {d['dev_p50_ms']:6.3f} ms  p99 {d['dev_p99_ms']:7.3f} ms  max {d['dev_max_ms']:7.2f} ms  late {d['late_pct']:5.1f} %  ticks {d['ticks']}/{d['expected']}")
PY
}
echo "deviation of each tick interval from 10 ms (100 Hz), $CPUS, ${DUR}s each"
run "C++ alone" "" "$CPP"
run "C++ + 30 ms work, single-threaded executor" "" "$CPP --heavy-ms 30"
run "C++ + 30 ms work, multi-threaded + callback groups" "" "$CPP --heavy-ms 30 --mt"
run "Python alone" "" "$PY"
run "Python + 30 ms work, single-threaded executor" "" "$PY --heavy-ms 30"
run "Python + 30 ms work, multi-threaded + callback groups" "" "$PY --heavy-ms 30 --mt"
run "C++ alone, CPU fully loaded" "" "$LOAD $CPP"
run "C++ alone, CPU fully loaded, SCHED_FIFO 80" "--cap-add SYS_NICE --ulimit rtprio=99" "$LOAD chrt -f 80 $CPP"
run "Python alone, CPU fully loaded" "" "$LOAD $PY"
echo "results: $OUT/loop.jsonl"
