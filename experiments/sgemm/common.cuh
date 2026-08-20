// ---------------------------------------------------------------------------
// common.cuh -- error checking, device interrogation, timing protocol and CSV
// output for the SGEMM optimisation study.
//
// Part of the term paper "The SIMT Bargain" (ELL305, IIT Delhi).
//
// The timing protocol is deliberately conservative because the whole point of
// the study is that the reported numbers can be trusted:
//
//   * every kernel is run WARMUP times and those runs are discarded, so that
//     the measurement is not paying for JIT compilation, first-touch page
//     faults, or the clock ramping up from idle;
//   * every measured run is bracketed by its own pair of CUDA events, so the
//     per-run distribution is available rather than only a mean;
//   * the reported time is the MEDIAN of the measured runs, not the minimum.
//     The minimum flatters a kernel by reporting a lucky run on a boosted
//     clock; the median is what the kernel actually delivers. The minimum and
//     maximum are recorded as well so the spread is visible;
//   * the device is synchronised before the first event and after the last.
//
// Clock behaviour on a consumer part is not under our control, which is why
// Appendix C of the paper reports the clock policy alongside the numbers.
// ---------------------------------------------------------------------------
#ifndef SIMT_COMMON_CUH
#define SIMT_COMMON_CUH

#include <cuda_runtime.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

// --------------------------------------------------------------------------
// Error checking
// --------------------------------------------------------------------------
#define CUDA_CHECK(call)                                                      \
  do {                                                                        \
    cudaError_t err_ = (call);                                                \
    if (err_ != cudaSuccess) {                                                \
      std::fprintf(stderr, "CUDA error %s:%d: %s\n", __FILE__, __LINE__,      \
                   cudaGetErrorString(err_));                                 \
      std::exit(EXIT_FAILURE);                                                \
    }                                                                         \
  } while (0)

#define CUDA_CHECK_LAST() CUDA_CHECK(cudaGetLastError())

// --------------------------------------------------------------------------
// Device description. Everything here is queried, never assumed, so that the
// paper can state the platform exactly.
// --------------------------------------------------------------------------
struct DeviceInfo {
  std::string name;
  int sm_count = 0;
  int cc_major = 0;
  int cc_minor = 0;
  int clock_khz = 0;             // nominal SM clock
  int mem_clock_khz = 0;         // nominal memory clock
  int mem_bus_bits = 0;
  int l2_bytes = 0;
  int regs_per_sm = 0;
  int smem_per_sm = 0;
  int smem_per_block = 0;
  int max_threads_per_sm = 0;
  int max_threads_per_block = 0;
  int warp_size = 0;
  size_t global_bytes = 0;
  int driver_version = 0;
  int runtime_version = 0;

  // Theoretical peaks derived from the queried clocks. These are the vendor
  // arithmetic, not a measurement: the study also measures both roofs with
  // microbenchmarks (see machine.cuh) and the paper plots the measured ones.
  double theoretical_bandwidth_gbs() const {
    // Double data rate: two transfers per clock.
    return 2.0 * (mem_clock_khz * 1e3) * (mem_bus_bits / 8.0) / 1e9;
  }
  double theoretical_fp32_gflops(int fp32_cores_per_sm) const {
    // Two floating-point operations per fused multiply-add.
    return 2.0 * fp32_cores_per_sm * sm_count * (clock_khz * 1e3) / 1e9;
  }
};

inline DeviceInfo query_device(int dev = 0) {
  cudaDeviceProp p{};
  CUDA_CHECK(cudaGetDeviceProperties(&p, dev));
  DeviceInfo d;
  d.name = p.name;
  d.sm_count = p.multiProcessorCount;
  d.cc_major = p.major;
  d.cc_minor = p.minor;
  d.clock_khz = p.clockRate;
  d.mem_clock_khz = p.memoryClockRate;
  d.mem_bus_bits = p.memoryBusWidth;
  d.l2_bytes = p.l2CacheSize;
  d.regs_per_sm = p.regsPerMultiprocessor;
  d.smem_per_sm = static_cast<int>(p.sharedMemPerMultiprocessor);
  d.smem_per_block = static_cast<int>(p.sharedMemPerBlock);
  d.max_threads_per_sm = p.maxThreadsPerMultiProcessor;
  d.max_threads_per_block = p.maxThreadsPerBlock;
  d.warp_size = p.warpSize;
  d.global_bytes = p.totalGlobalMem;
  CUDA_CHECK(cudaDriverGetVersion(&d.driver_version));
  CUDA_CHECK(cudaRuntimeGetVersion(&d.runtime_version));
  return d;
}

inline void print_device(const DeviceInfo& d) {
  std::printf("device            : %s (sm_%d%d)\n", d.name.c_str(), d.cc_major,
              d.cc_minor);
  std::printf("multiprocessors   : %d\n", d.sm_count);
  std::printf("SM clock          : %.0f MHz\n", d.clock_khz / 1000.0);
  std::printf("memory            : %.0f MHz x %d bit -> %.1f GB/s theoretical\n",
              d.mem_clock_khz / 1000.0, d.mem_bus_bits,
              d.theoretical_bandwidth_gbs());
  std::printf("L2                : %.1f KiB\n", d.l2_bytes / 1024.0);
  std::printf("registers per SM  : %d (32-bit)\n", d.regs_per_sm);
  std::printf("shared per SM     : %.0f KiB (max %.0f KiB per block)\n",
              d.smem_per_sm / 1024.0, d.smem_per_block / 1024.0);
  std::printf("threads per SM    : %d (%d warps)\n", d.max_threads_per_sm,
              d.max_threads_per_sm / d.warp_size);
  std::printf("global memory     : %.2f GiB\n",
              d.global_bytes / (1024.0 * 1024.0 * 1024.0));
  std::printf("driver / runtime  : %d / %d\n", d.driver_version,
              d.runtime_version);
}

// --------------------------------------------------------------------------
// Timing
// --------------------------------------------------------------------------
struct Timing {
  double median_ms = 0.0;
  double min_ms = 0.0;
  double max_ms = 0.0;
  int runs = 0;
};

inline Timing summarise(std::vector<float>& samples) {
  Timing t;
  if (samples.empty()) return t;
  std::sort(samples.begin(), samples.end());
  const size_t n = samples.size();
  t.runs = static_cast<int>(n);
  t.min_ms = samples.front();
  t.max_ms = samples.back();
  t.median_ms =
      (n % 2 == 1) ? samples[n / 2]
                   : 0.5 * (samples[n / 2 - 1] + samples[n / 2]);
  return t;
}

// Runs `launch` WARMUP times untimed, then `iters` times with one event pair
// per run, and returns the distribution summary.
template <typename LaunchFn>
inline Timing time_kernel(LaunchFn launch, int warmup, int iters) {
  cudaEvent_t start, stop;
  CUDA_CHECK(cudaEventCreate(&start));
  CUDA_CHECK(cudaEventCreate(&stop));

  for (int i = 0; i < warmup; ++i) launch();
  CUDA_CHECK(cudaGetLastError());
  CUDA_CHECK(cudaDeviceSynchronize());

  std::vector<float> samples;
  samples.reserve(iters);
  for (int i = 0; i < iters; ++i) {
    CUDA_CHECK(cudaEventRecord(start));
    launch();
    CUDA_CHECK(cudaEventRecord(stop));
    CUDA_CHECK(cudaEventSynchronize(stop));
    float ms = 0.f;
    CUDA_CHECK(cudaEventElapsedTime(&ms, start, stop));
    samples.push_back(ms);
  }
  CUDA_CHECK(cudaGetLastError());

  CUDA_CHECK(cudaEventDestroy(start));
  CUDA_CHECK(cudaEventDestroy(stop));
  return summarise(samples);
}

// --------------------------------------------------------------------------
// Cost model. The traffic model below is what the chapter derives
// analytically; the harness computes it from the tile parameters so that the
// derivation in the paper and the number in the table cannot drift apart.
//
// For a block tile of BM by BN output elements, the A matrix is re-read once
// per column-block and B once per row-block, so with square N:
//
//   bytes = 4 * ( N^2 * N/BN      // reads of A
//               + N^2 * N/BM      // reads of B
//               + N^2             // read of C  (beta != 0)
//               + N^2 )           // write of C
//
// A version with no blocking at all (one thread, one output element, no reuse)
// is the BM = BN = 1 case, which reproduces the 2*N^3 element reads of the
// naive kernel.
// --------------------------------------------------------------------------
struct CostModel {
  double bytes = 0.0;
  double flops = 0.0;
  double ai = 0.0;  // FLOP per byte
};

// ab_bytes is the size of one element of A and B, which is two rather than
// four for the half-precision version of the kernel; c_bytes is the size of an
// element of C, which stays four because the accumulation is single precision.
inline CostModel cost_model(long long N, int BM, int BN, int ab_bytes = 4,
                            int c_bytes = 4) {
  CostModel c;
  const double n = static_cast<double>(N);
  c.flops = 2.0 * n * n * n;
  const double reads_A = n * n * (n / static_cast<double>(BN));
  const double reads_B = n * n * (n / static_cast<double>(BM));
  const double rw_C = 2.0 * n * n;  // one read and one write of C
  c.bytes = ab_bytes * (reads_A + reads_B) + c_bytes * rw_C;
  c.ai = c.flops / c.bytes;
  return c;
}

inline double gflops_of(double flops, double ms) {
  return flops / (ms * 1e-3) / 1e9;
}

// --------------------------------------------------------------------------
// Verification. The reference is the vendor library result, computed once per
// problem size; every version is compared against it. Half-precision versions
// compute a different function of the same inputs and are therefore held to a
// looser tolerance, which the paper states explicitly rather than hiding.
// --------------------------------------------------------------------------
struct ErrorReport {
  double max_abs = 0.0;
  double rel_fro = 0.0;  // ||X - ref||_F / ||ref||_F
  bool pass = false;
};

inline ErrorReport compare(const std::vector<float>& got,
                           const std::vector<float>& ref, double tol) {
  ErrorReport e;
  double num = 0.0, den = 0.0;
  const size_t n = std::min(got.size(), ref.size());
  for (size_t i = 0; i < n; ++i) {
    const double d = static_cast<double>(got[i]) - static_cast<double>(ref[i]);
    e.max_abs = std::max(e.max_abs, std::fabs(d));
    num += d * d;
    den += static_cast<double>(ref[i]) * static_cast<double>(ref[i]);
  }
  e.rel_fro = (den > 0.0) ? std::sqrt(num / den) : 0.0;
  e.pass = (e.rel_fro <= tol) && std::isfinite(e.rel_fro);
  return e;
}

// --------------------------------------------------------------------------
// Static occupancy, obtained from the runtime rather than guessed. This is the
// theoretical occupancy of the launch configuration, which is what the
// integer-programme argument in the paper predicts; it is not the achieved
// occupancy that a profiler would report.
// --------------------------------------------------------------------------
struct LaunchFacts {
  int regs_per_thread = 0;
  int smem_static = 0;
  int smem_dynamic = 0;
  int blocks_per_sm = 0;
  double occupancy = 0.0;
  int threads_per_block = 0;
};

template <typename KernelPtr>
inline LaunchFacts launch_facts(KernelPtr kernel, int threads_per_block,
                                size_t dynamic_smem, const DeviceInfo& d) {
  LaunchFacts f;
  cudaFuncAttributes a{};
  CUDA_CHECK(cudaFuncGetAttributes(&a, reinterpret_cast<const void*>(kernel)));
  f.regs_per_thread = a.numRegs;
  f.smem_static = static_cast<int>(a.sharedSizeBytes);
  f.smem_dynamic = static_cast<int>(dynamic_smem);
  f.threads_per_block = threads_per_block;
  CUDA_CHECK(cudaOccupancyMaxActiveBlocksPerMultiprocessor(
      &f.blocks_per_sm, reinterpret_cast<const void*>(kernel),
      threads_per_block, dynamic_smem));
  f.occupancy = 100.0 * f.blocks_per_sm * threads_per_block /
                static_cast<double>(d.max_threads_per_sm);
  return f;
}

// --------------------------------------------------------------------------
// CSV output. One row per (problem size, version). The paper's tables and
// plots are generated from this file by make_tables.py, so no performance
// number is ever typed into the LaTeX sources by hand.
// --------------------------------------------------------------------------
inline const char* csv_header() {
  return "gpu_name,cc,sm_count,sm_clock_mhz,mem_clock_mhz,mem_bus_bits,"
         "driver,runtime,N,version,label,precision,"
         "time_ms_median,time_ms_min,time_ms_max,runs,gflops_median,"
         "model_bytes,model_ai,threads_per_block,blocks_per_sm,occupancy_pct,"
         "regs_per_thread,smem_bytes,max_abs_err,rel_fro_err,verified\n";
}

struct Row {
  int N = 0;
  int version = 0;
  std::string label;
  std::string precision;
  Timing t;
  CostModel cost;
  LaunchFacts facts;
  ErrorReport err;
};

inline void write_row(std::FILE* f, const DeviceInfo& d, const Row& r) {
  std::fprintf(
      f,
      "\"%s\",%d.%d,%d,%.0f,%.0f,%d,%d,%d,%d,%d,\"%s\",\"%s\","
      "%.6f,%.6f,%.6f,%d,%.3f,%.0f,%.4f,%d,%d,%.2f,%d,%d,%.6g,%.6g,%d\n",
      d.name.c_str(), d.cc_major, d.cc_minor, d.sm_count,
      d.clock_khz / 1000.0, d.mem_clock_khz / 1000.0, d.mem_bus_bits,
      d.driver_version, d.runtime_version, r.N, r.version, r.label.c_str(),
      r.precision.c_str(), r.t.median_ms, r.t.min_ms, r.t.max_ms, r.t.runs,
      gflops_of(r.cost.flops, r.t.median_ms), r.cost.bytes, r.cost.ai,
      r.facts.threads_per_block, r.facts.blocks_per_sm, r.facts.occupancy,
      r.facts.regs_per_thread, r.facts.smem_static + r.facts.smem_dynamic,
      r.err.max_abs, r.err.rel_fro, r.err.pass ? 1 : 0);
  std::fflush(f);
}

#endif  // SIMT_COMMON_CUH
