// loop_bench: how steady is a control loop? A timer at --hz (the "controller") records when it really runs.
// Optionally a second timer does --heavy-ms of CPU work at --heavy-hz in the same node (a map update, a scan
// filter, a planner step), on the same single-threaded executor or, with --mt, on a multi-threaded executor with
// one callback group per timer. Writes the tick interval statistics as JSON.
//   loop_bench --hz 100 --duration 20 [--heavy-ms 30 --heavy-hz 10] [--mt] --out loop.json
#include <algorithm>
#include <chrono>
#include <cmath>
#include <fstream>
#include <string>
#include <thread>
#include <vector>

#include "rclcpp/rclcpp.hpp"

static int64_t mono_ns() {
  timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return int64_t(ts.tv_sec) * 1000000000LL + ts.tv_nsec;
}

int main(int argc, char** argv) {
  double hz = 100, duration = 20, heavy_ms = 0, heavy_hz = 10;
  bool mt = false;
  std::string out = "loop.json";
  for (int i = 1; i < argc; i++) {
    std::string a = argv[i];
    auto next = [&]() { return std::string(i + 1 < argc ? argv[++i] : "0"); };
    if (a == "--hz") hz = std::stod(next());
    else if (a == "--duration") duration = std::stod(next());
    else if (a == "--heavy-ms") heavy_ms = std::stod(next());
    else if (a == "--heavy-hz") heavy_hz = std::stod(next());
    else if (a == "--mt") mt = true;
    else if (a == "--out") out = next();
  }
  rclcpp::init(argc, argv, rclcpp::InitOptions(), rclcpp::SignalHandlerOptions::None);
  auto node = std::make_shared<rclcpp::Node>("loop_bench");
  auto g_ctrl = node->create_callback_group(rclcpp::CallbackGroupType::MutuallyExclusive);
  auto g_heavy = node->create_callback_group(rclcpp::CallbackGroupType::MutuallyExclusive);
  std::vector<int64_t> ticks;
  ticks.reserve(size_t(hz * duration * 1.2));
  auto ctrl = node->create_wall_timer(std::chrono::nanoseconds(int64_t(1e9 / hz)),
                                      [&]() { ticks.push_back(mono_ns()); }, mt ? g_ctrl : nullptr);
  rclcpp::TimerBase::SharedPtr heavy;
  if (heavy_ms > 0) {
    heavy = node->create_wall_timer(std::chrono::nanoseconds(int64_t(1e9 / heavy_hz)), [&]() {
      int64_t end = mono_ns() + int64_t(heavy_ms * 1e6);
      volatile double x = 0;
      while (mono_ns() < end) x += std::sqrt(x + 1.0);  // CPU-bound work
    }, mt ? g_heavy : nullptr);
  }
  std::unique_ptr<rclcpp::Executor> ex;
  if (mt) ex = std::make_unique<rclcpp::executors::MultiThreadedExecutor>(rclcpp::ExecutorOptions(), 2);
  else ex = std::make_unique<rclcpp::executors::SingleThreadedExecutor>();
  ex->add_node(node);
  // spin() in its own thread: a MultiThreadedExecutor only uses its thread pool in spin(), not in spin_once().
  std::thread spinner([&]() { ex->spin(); });
  std::this_thread::sleep_for(std::chrono::nanoseconds(int64_t(duration * 1e9)));
  ex->cancel();
  spinner.join();
  rclcpp::shutdown();

  double period_ms = 1000.0 / hz;
  std::vector<double> dev;
  for (size_t i = 1; i < ticks.size(); i++) dev.push_back(std::fabs((ticks[i] - ticks[i - 1]) / 1e6 - period_ms));
  std::sort(dev.begin(), dev.end());
  auto pct = [&](double q) { return dev.empty() ? -1.0 : dev[std::min(dev.size() - 1, size_t(q * dev.size()))]; };
  size_t late = std::count_if(dev.begin(), dev.end(), [&](double d) { return d > 0.5 * period_ms; });
  std::ofstream o(out);
  o << "{\"lang\":\"cpp\",\"hz\":" << hz << ",\"ticks\":" << ticks.size() << ",\"expected\":" << int(hz * duration)
    << ",\"dev_p50_ms\":" << pct(0.5) << ",\"dev_p99_ms\":" << pct(0.99) << ",\"dev_max_ms\":" << (dev.empty() ? -1 : dev.back())
    << ",\"late_pct\":" << (dev.empty() ? 0 : 100.0 * late / dev.size()) << "}\n";
  return 0;
}
