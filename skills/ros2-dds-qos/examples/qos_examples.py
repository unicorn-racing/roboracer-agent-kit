"""QoS that matches, in rclpy (rclcpp has the same names). Copy what you need into your node."""
from rclpy.qos import (QoSProfile, ReliabilityPolicy, DurabilityPolicy, HistoryPolicy,
                       qos_profile_sensor_data)

# Sensor streams (lidar, IMU, odometry from drivers): best effort reads from BOTH best-effort and reliable publishers.
SENSOR = qos_profile_sensor_data            # best effort, keep last 5

# Latched data (/map, /tf_static, robot_description): get the last message even when you start later.
LATCHED = QoSProfile(depth=1, reliability=ReliabilityPolicy.RELIABLE,
                     durability=DurabilityPolicy.TRANSIENT_LOCAL, history=HistoryPolicy.KEEP_LAST)

# Drive commands: never queue old commands. The node that drives the motor must still time them out itself.
COMMAND = QoSProfile(depth=1, reliability=ReliabilityPolicy.RELIABLE, history=HistoryPolicy.KEEP_LAST)

# Usage:
#   self.create_subscription(LaserScan, "/scan", self.on_scan, SENSOR)
#   self.create_subscription(OccupancyGrid, "/map", self.on_map, LATCHED)
#   self.pub = self.create_publisher(AckermannDriveStamped, "/drive", COMMAND)
#
# Command timeout on arrival time (steady clock), not on header stamps:
#   self.last = time.monotonic()            # in the command callback
#   if time.monotonic() - self.last > 0.3:  # in the control loop
#       send_zero()
