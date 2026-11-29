#!/usr/bin/env python3
"""stamp_check.py: for every topic that has a std_msgs/Header (or the ones you name), measure on the running car
- rate and interval jitter (how steady the sensor/driver publishes),
- age at arrival = receive time - header.stamp (p50 / p99): how old the data is when a node gets it, which includes
  the sensor's own stamping convention (e.g. a lidar frame stamped at its start) and the driver's processing.
Read-only (subscribes best effort). Run where the stack runs, same ROS_DOMAIN_ID / RMW / DDS config:
    python3 stamp_check.py                 # all stamped topics, 10 s
    python3 stamp_check.py /scan /imu/data --seconds 20
Ages are only meaningful when publisher and checker share a clock (same computer, or synced clocks).
"""
import argparse
import statistics
import time

import rclpy
from rclpy.qos import qos_profile_sensor_data
from rosidl_runtime_py.utilities import get_message

ap = argparse.ArgumentParser()
ap.add_argument("topics", nargs="*")
ap.add_argument("--seconds", type=float, default=10)
a = ap.parse_args()

rclpy.init()
node = rclpy.create_node("stamp_check")
time.sleep(1.5)  # discovery
graph = dict(node.get_topic_names_and_types())
names = a.topics or sorted(graph)
data = {}
for t in names:
    if t not in graph:
        print(f"{t}: not in the graph")
        continue
    try:
        cls = get_message(graph[t][0])
    except (AttributeError, ModuleNotFoundError, ValueError):
        continue
    if "header" not in cls.get_fields_and_field_types():
        continue
    data[t] = ([], [])

    def cb(msg, t=t):
        now = node.get_clock().now().nanoseconds
        st = msg.header.stamp.sec * 1_000_000_000 + msg.header.stamp.nanosec
        data[t][0].append(time.monotonic())
        data[t][1].append(None if st == 0 else (now - st) / 1e6)   # stamp 0 = the publisher never set it

    node.create_subscription(cls, t, cb, qos_profile_sensor_data)

end = time.monotonic() + a.seconds
while time.monotonic() < end:
    rclpy.spin_once(node, timeout_sec=0.05)

pct = lambda v, q: sorted(v)[min(len(v) - 1, int(q * len(v)))]
print(f"{'topic':34s} {'rate Hz':>8s} {'interval p99 / mean':>20s} {'age p50 ms':>11s} {'age p99 ms':>11s}")
for t, (arr, age) in data.items():
    if len(arr) < 3:
        print(f"{t:34s} {'silent':>8s}")
        continue
    iv = [arr[i] - arr[i - 1] for i in range(1, len(arr))]
    mean = statistics.mean(iv)
    ages = [x for x in age if x is not None]
    tail = f"{pct(ages, .5):11.2f} {pct(ages, .99):11.2f}" if ages else f"{'stamp 0 (not set)':>23s}"
    print(f"{t:34s} {len(arr) / a.seconds:8.1f} {pct(iv, .99) / mean:19.2f}x {tail}")
rclpy.shutdown()
