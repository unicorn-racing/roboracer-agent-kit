#!/usr/bin/env bash
# QoS over a lossy link: a "car" container publishes a 2D scan (9 KB, 40 Hz) and odometry (700 B, 50 Hz) to a
# "laptop" container, through Linux netem (WiFi-like delay and loss on both sides). Compares reliable vs best effort
# for each RMW: latency p50/p99/max and the share of messages that arrive.
#   ./qos_link.sh                                  default link profiles x QoS x RMW
#   LINKS="clean|delay 2ms 1ms loss 5%" ./qos_link.sh
# Needs Docker (containers get NET_ADMIN for tc inside their own network namespace only). Run run.sh once first (image).
set -euo pipefail
cd "$(dirname "$0")"
IMG=${IMG:-roboracer-bench:jazzy}; DUR=${DUR:-20}
OUT=${OUT:-$PWD/out/qos-$(date +%Y%m%d-%H%M%S)}; mkdir -p "$OUT"
IFS='|' read -r -a LINKS <<< "${LINKS:-clean|delay 2ms 1ms loss 1%|delay 2ms 1ms loss 5%}"
RMWS=${RMWS:-fastdds cyclone}
docker build -q -t "$IMG" . >/dev/null
docker network inspect dds-bench >/dev/null 2>&1 || docker network create --internal dds-bench >/dev/null
BIN=/ws/install/rr_bench/lib/rr_bench/dds_bench
for link in "${LINKS[@]}"; do
  [ "$link" = clean ] && TC=true || TC="tc qdisc add dev eth0 root netem $link"
  for rmw in $RMWS; do
    case $rmw in fastdds) R=rmw_fastrtps_cpp ;; cyclone) R=rmw_cyclonedds_cpp ;; esac
    for qos in reliable best_effort; do
      BE=""; [ $qos = best_effort ] && BE=--best-effort
      T0=$(python3 -c 'import time; print(time.monotonic_ns())')     # same clock in every container of this host
      common=(--rm -d --network dds-bench --cap-add NET_ADMIN -e RMW_IMPLEMENTATION=$R -e ROS_DOMAIN_ID=43 -v "$OUT:/out")
      docker run "${common[@]}" --name ddsq-car "$IMG" bash -c "$TC && $BIN --name car --pub /scan:40:9000 --pub /odom:50:700 --duration $((DUR+3)) --t0 $T0 $BE --out /tmp/car.json" >/dev/null
      docker run "${common[@]}" --name ddsq-laptop "$IMG" bash -c "$TC && $BIN --name laptop --sub /scan --sub /odom --duration $DUR --warmup 3 --t0 $T0 $BE --out /out/l.json" >/dev/null
      docker wait ddsq-laptop >/dev/null; docker rm -f ddsq-car >/dev/null 2>&1 || true
      docker run --rm -i -v "$OUT:/out" "$IMG" python3 - "$link" "$rmw" "$qos" <<'EOF' | tee -a "$OUT/qos.txt"
import json, sys
link, rmw, qos = sys.argv[1:]
d = json.load(open("/out/l.json"))
for t, s in sorted(d["subs"].items()):
    got = 100.0 * s["count"] / s["expected"] if s["expected"] else 0.0
    row = dict(link=link, rmw=rmw, qos=qos, topic=t, arrived_pct=round(got, 1), p50_us=round(s["p50_us"]),
               p99_us=round(s["p99_us"]), max_us=round(s["max_us"]))
    open("/out/qos.jsonl", "a").write(json.dumps(row) + "\n")
    print(f"{link:24s} {rmw:8s} {qos:12s} {t:6s} arrived {got:5.1f} %  p50 {s['p50_us']/1000:7.2f} ms  p99 {s['p99_us']/1000:7.2f} ms  max {s['max_us']/1000:7.2f} ms")
EOF
    done
  done
done
echo "results: $OUT/qos.jsonl"
