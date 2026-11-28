// dds_bench: one process = one ROS 2 node. Publishes byte topics at a rate and size, subscribes to others, and
// writes what it measured as JSON: per subscribed topic the first arrival (discovery), latency percentiles, loss;
// for the process its CPU time and peak memory. Latency uses CLOCK_MONOTONIC stamps written into the payload, so all
// nodes must run on the same machine (they do: orchestrate.py starts them in one container).
//
//   dds_bench --name n3 --pub /t3_0:50:256 --sub /t1_0 --sub /t2_1 --duration 20 --warmup 2 --t0 <ns> --out n3.json
//             [--best-effort]
#include <sys/resource.h>

#include <algorithm>
#include <chrono>
#include <cstring>
#include <fstream>
#include <map>
#include <memory>
#include <string>
#include <vector>

#include "rclcpp/rclcpp.hpp"
#include "std_msgs/msg/u_int8_multi_array.hpp"

using Bytes = std_msgs::msg::UInt8MultiArray;

static int64_t mono_ns() {
  timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return int64_t(ts.tv_sec) * 1000000000LL + ts.tv_nsec;
}

struct PubSpec { std::string topic; double hz; size_t size; };

struct SubStats {
  int64_t first_rx = -1;      // monotonic ns of the first message
  uint64_t count = 0;         // messages after warmup
  uint64_t min_seq = UINT64_MAX, max_seq = 0;
  std::vector<double> lat_us; // after warmup
};

class Bench : public rclcpp::Node {
 public:
  Bench(const std::string& name, const std::vector<PubSpec>& pubs, const std::vector<std::string>& subs,
        double warmup, bool best_effort)
      : Node(name), warmup_ns_(int64_t(warmup * 1e9)) {
    rclcpp::QoS qos(10);
    if (best_effort) qos.best_effort();
    for (const auto& p : pubs) {
      auto pub = create_publisher<Bytes>(p.topic, qos);
      auto msg = std::make_shared<Bytes>();
      msg->data.resize(std::max<size_t>(p.size, 16));
      auto seq = std::make_shared<uint64_t>(0);
      auto period = std::chrono::nanoseconds(int64_t(1e9 / p.hz));
      timers_.push_back(create_wall_timer(period, [pub, msg, seq, this, t = p.topic]() {
        int64_t now = mono_ns();
        uint64_t s = (*seq)++;
        std::memcpy(msg->data.data(), &now, 8);
        std::memcpy(msg->data.data() + 8, &s, 8);
        pub->publish(*msg);
        sent_[t] = s + 1;
      }));
      pubs_.push_back(pub);
    }
    for (const auto& t : subs) {
      stats_[t];
      subs_.push_back(create_subscription<Bytes>(t, qos, [this, t](const Bytes& m) {
        int64_t now = mono_ns();
        if (m.data.size() < 16) return;
        int64_t stamp; uint64_t s;
        std::memcpy(&stamp, m.data.data(), 8);
        std::memcpy(&s, m.data.data() + 8, 8);
        auto& st = stats_[t];
        if (st.first_rx < 0) st.first_rx = now;
        if (now - st.first_rx < warmup_ns_) return;
        st.count++;
        st.min_seq = std::min(st.min_seq, s);
        st.max_seq = std::max(st.max_seq, s);
        st.lat_us.push_back((now - stamp) / 1000.0);
      }));
    }
  }

  void write(const std::string& path, int64_t t0, double wall_s) {
    rusage ru{};
    getrusage(RUSAGE_SELF, &ru);
    double cpu = ru.ru_utime.tv_sec + ru.ru_utime.tv_usec * 1e-6 + ru.ru_stime.tv_sec + ru.ru_stime.tv_usec * 1e-6;
    std::ofstream o(path);
    o << "{\"name\":\"" << get_name() << "\",\"cpu_s\":" << cpu << ",\"wall_s\":" << wall_s
      << ",\"maxrss_kb\":" << ru.ru_maxrss << ",\"sent\":{";
    bool first = true;
    for (auto& [t, n] : sent_) { o << (first ? "" : ",") << "\"" << t << "\":" << n; first = false; }
    o << "},\"subs\":{";
    first = true;
    for (auto& [t, st] : stats_) {
      auto& v = st.lat_us;
      std::sort(v.begin(), v.end());
      auto pct = [&](double q) { return v.empty() ? -1.0 : v[std::min(v.size() - 1, size_t(q * v.size()))]; };
      uint64_t expected = st.count ? st.max_seq - st.min_seq + 1 : 0;
      o << (first ? "" : ",") << "\"" << t << "\":{\"discovery_ms\":"
        << (st.first_rx < 0 ? -1.0 : (st.first_rx - t0) / 1e6) << ",\"count\":" << st.count
        << ",\"expected\":" << expected << ",\"p50_us\":" << pct(0.5) << ",\"p99_us\":" << pct(0.99)
        << ",\"max_us\":" << (v.empty() ? -1.0 : v.back()) << "}";
      first = false;
    }
    o << "}}\n";
  }

 private:
  int64_t warmup_ns_;
  std::vector<rclcpp::TimerBase::SharedPtr> timers_;
  std::vector<rclcpp::Publisher<Bytes>::SharedPtr> pubs_;
  std::vector<rclcpp::Subscription<Bytes>::SharedPtr> subs_;
  std::map<std::string, SubStats> stats_;
  std::map<std::string, uint64_t> sent_;
};

int main(int argc, char** argv) {
  std::string name = "bench", out = "bench.json";
  std::vector<PubSpec> pubs;
  std::vector<std::string> subs;
  double duration = 20, warmup = 2;
  int64_t t0 = mono_ns();
  bool best_effort = false;
  for (int i = 1; i < argc; i++) {
    std::string a = argv[i];
    auto next = [&]() { return std::string(i + 1 < argc ? argv[++i] : ""); };
    if (a == "--name") name = next();
    else if (a == "--out") out = next();
    else if (a == "--duration") duration = std::stod(next());
    else if (a == "--warmup") warmup = std::stod(next());
    else if (a == "--t0") t0 = std::stoll(next());
    else if (a == "--best-effort") best_effort = true;
    else if (a == "--sub") subs.push_back(next());
    else if (a == "--pub") {  // topic:hz:size
      std::string s = next();
      auto c1 = s.find(':'), c2 = s.rfind(':');
      pubs.push_back({s.substr(0, c1), std::stod(s.substr(c1 + 1, c2 - c1 - 1)), std::stoul(s.substr(c2 + 1))});
    }
  }
  rclcpp::init(argc, argv, rclcpp::InitOptions(), rclcpp::SignalHandlerOptions::None);
  auto node = std::make_shared<Bench>(name, pubs, subs, warmup, best_effort);
  int64_t start = mono_ns();
  rclcpp::executors::SingleThreadedExecutor ex;
  ex.add_node(node);
  while (rclcpp::ok() && mono_ns() - start < int64_t(duration * 1e9)) ex.spin_once(std::chrono::milliseconds(50));
  node->write(out, t0, (mono_ns() - start) / 1e9);
  rclcpp::shutdown();
  return 0;
}
