# Benchmark image of the RoboRacer agent kit: ROS 2 Jazzy with both RMWs (Fast DDS = Jazzy default, CycloneDDS),
# dds_bench and loop_bench (C++), loop_bench.py (rclpy).
FROM ros:jazzy-ros-base
RUN apt-get update && apt-get install -y --no-install-recommends \
      ros-jazzy-rmw-cyclonedds-cpp ros-jazzy-rmw-fastrtps-cpp build-essential python3-colcon-common-extensions iproute2 iputils-ping \
    && rm -rf /var/lib/apt/lists/*
COPY rr_bench /ws/src/rr_bench
RUN . /opt/ros/jazzy/setup.sh && cd /ws && colcon build --cmake-args -DCMAKE_BUILD_TYPE=Release && rm -rf build log
COPY orchestrate.py table.py loop_bench.py cyclonedds-local.xml entrypoint.sh /bench/
ENTRYPOINT ["/bench/entrypoint.sh"]
CMD ["bash"]
