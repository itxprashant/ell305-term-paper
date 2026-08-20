// ---------------------------------------------------------------------------
// machine.cuh -- microbenchmarks that measure the two Roofline ceilings.
//
// Part of the term paper "The SIMT Bargain" (ELL305, IIT Delhi).
//
// The Roofline model needs two machine constants: the peak arithmetic rate and
// the peak achievable memory bandwidth. Both are usually quoted from a vendor
// specification sheet, which produces a roof no real kernel can touch and
// makes every measured point look worse than it is. This study measures both
// instead, so that the roof and the points on the plot come from the same
// silicon under the same clock policy on the same afternoon.
//
//   peak_bandwidth_gbs()  a streaming read-modify-write over an array much
//                         larger than the last-level cache, with 128-bit
//                         accesses and enough resident warps to saturate the
//                         memory system. Traffic is counted as one read plus
//                         one write per element, which is what the hardware
//                         actually moves.
//
//   peak_fp32_gflops()    a long chain of independent fused multiply-adds held
//                         entirely in registers, with no memory traffic at all
//                         and enough independent chains per thread to cover
//                         the arithmetic pipeline latency.
//
//   peak_hmma_gflops()    the same idea for the matrix unit: a loop of matrix
//                         multiply-accumulate instructions on fragments that
//                         never leave the register file.
//
// All three are lower bounds on what the hardware can do, and are reported as
// measured ceilings rather than as theoretical peaks.
// ---------------------------------------------------------------------------
#ifndef SIMT_MACHINE_CUH
#define SIMT_MACHINE_CUH

#include <cuda_runtime.h>
#include <cuda_fp16.h>
#include <mma.h>

#include "common.cuh"

// --------------------------------------------------------------------------
// Streaming bandwidth: y[i] = a * x[i] + y[i], the classic triad restricted to
// two streams so the traffic accounting is unambiguous.
// --------------------------------------------------------------------------
__global__ void bw_triad(const float4* __restrict__ x, float4* __restrict__ y,
                         float a, long long n4) {
  long long i = static_cast<long long>(blockIdx.x) * blockDim.x + threadIdx.x;
  const long long stride =
      static_cast<long long>(gridDim.x) * blockDim.x;
  for (; i < n4; i += stride) {
    float4 xv = x[i];
    float4 yv = y[i];
    yv.x += a * xv.x;
    yv.y += a * xv.y;
    yv.z += a * xv.z;
    yv.w += a * xv.w;
    y[i] = yv;
  }
}

// --------------------------------------------------------------------------
// Register-resident fused multiply-add throughput. Sixteen independent
// accumulators per thread give the scheduler enough instruction-level
// parallelism that the measurement reflects issue throughput rather than the
// dependent-operation latency.
// --------------------------------------------------------------------------
__global__ void fma_peak(float* __restrict__ sink, int iters, float seed) {
  float a[16];
  float b = seed + threadIdx.x * 1e-3f;
  float c = seed * 0.5f + 1.0f;
#pragma unroll
  for (int i = 0; i < 16; ++i) a[i] = seed + i;

  for (int it = 0; it < iters; ++it) {
#pragma unroll
    for (int i = 0; i < 16; ++i) a[i] = fmaf(a[i], b, c);
  }

  float s = 0.0f;
#pragma unroll
  for (int i = 0; i < 16; ++i) s += a[i];
  // The store is guarded so it never executes, but the compiler cannot prove
  // that, so the arithmetic above is not eliminated as dead code.
  if (s == 1.2345678e30f) sink[0] = s;
}

// --------------------------------------------------------------------------
// Matrix unit throughput. Four independent accumulator fragments per warp,
// operands never reloaded, so the loop measures the issue rate of the matrix
// instruction itself.
// --------------------------------------------------------------------------
__global__ void hmma_peak(float* __restrict__ sink, int iters) {
#if !defined(__CUDA_ARCH__) || __CUDA_ARCH__ >= 700
  using namespace nvcuda;
  wmma::fragment<wmma::matrix_a, 16, 16, 16, __half, wmma::row_major> fa;
  wmma::fragment<wmma::matrix_b, 16, 16, 16, __half, wmma::col_major> fb;
  wmma::fragment<wmma::accumulator, 16, 16, 16, float> acc[4];

  wmma::fill_fragment(fa, __float2half(1.0f));
  wmma::fill_fragment(fb, __float2half(1.0f));
#pragma unroll
  for (int j = 0; j < 4; ++j) wmma::fill_fragment(acc[j], 0.0f);

  for (int it = 0; it < iters; ++it) {
#pragma unroll
    for (int j = 0; j < 4; ++j) wmma::mma_sync(acc[j], fa, fb, acc[j]);
  }

  float s = 0.0f;
#pragma unroll
  for (int j = 0; j < 4; ++j) s += acc[j].x[0];
  if (s == 1.2345678e30f) sink[0] = s;
#else
  (void)sink;
  (void)iters;
#endif
}

// --------------------------------------------------------------------------
// Drivers
// --------------------------------------------------------------------------
struct MachinePeaks {
  double bandwidth_gbs = 0.0;
  double fp32_gflops = 0.0;
  double hmma_gflops = 0.0;  // zero if the matrix unit was not exercised
  double ridge_fp32 = 0.0;   // FLOP per byte
  double ridge_hmma = 0.0;
};

inline double measure_bandwidth(const DeviceInfo& d, int warmup, int iters) {
  // Size the arrays well beyond the last-level cache so that the measurement
  // is of DRAM and not of L2.
  const size_t bytes_target = 256ull * 1024 * 1024;  // 256 MiB per array
  const size_t n = bytes_target / sizeof(float);
  const size_t n4 = n / 4;

  float4 *x = nullptr, *y = nullptr;
  CUDA_CHECK(cudaMalloc(&x, n4 * sizeof(float4)));
  CUDA_CHECK(cudaMalloc(&y, n4 * sizeof(float4)));
  CUDA_CHECK(cudaMemset(x, 0, n4 * sizeof(float4)));
  CUDA_CHECK(cudaMemset(y, 0, n4 * sizeof(float4)));

  const int threads = 256;
  const int blocks = d.sm_count * 32;
  Timing t = time_kernel(
      [&] { bw_triad<<<blocks, threads>>>(x, y, 1.0001f, (long long)n4); },
      warmup, iters);

  // One read of x, one read of y and one write of y per element.
  const double moved = 3.0 * n * sizeof(float);
  const double gbs = moved / (t.median_ms * 1e-3) / 1e9;

  CUDA_CHECK(cudaFree(x));
  CUDA_CHECK(cudaFree(y));
  return gbs;
}

inline double measure_fp32(const DeviceInfo& d, int warmup, int iters) {
  const int threads = 256;
  const int blocks = d.sm_count * 8;
  const int inner = 1024;

  float* sink = nullptr;
  CUDA_CHECK(cudaMalloc(&sink, sizeof(float)));

  Timing t = time_kernel(
      [&] { fma_peak<<<blocks, threads>>>(sink, inner, 1.0f); }, warmup,
      iters);

  // 16 fused multiply-adds per inner iteration, two operations each.
  const double flops = 2.0 * 16.0 * inner * threads * blocks;
  const double gflops = flops / (t.median_ms * 1e-3) / 1e9;

  CUDA_CHECK(cudaFree(sink));
  return gflops;
}

inline double measure_hmma(const DeviceInfo& d, int warmup, int iters) {
  if (d.cc_major < 7) return 0.0;  // no matrix unit to exercise

  const int threads = 128;  // four warps
  const int blocks = d.sm_count * 8;
  const int inner = 512;

  float* sink = nullptr;
  CUDA_CHECK(cudaMalloc(&sink, sizeof(float)));

  Timing t = time_kernel([&] { hmma_peak<<<blocks, threads>>>(sink, inner); },
                         warmup, iters);

  // Each mma_sync performs a 16x16x16 multiply-accumulate: 2*16*16*16 flops,
  // issued once per warp, four per inner iteration.
  const double per_warp = 4.0 * 2.0 * 16.0 * 16.0 * 16.0 * inner;
  const double warps = static_cast<double>(blocks) * (threads / 32);
  const double gflops = per_warp * warps / (t.median_ms * 1e-3) / 1e9;

  CUDA_CHECK(cudaFree(sink));
  return gflops;
}

inline MachinePeaks measure_machine(const DeviceInfo& d, int warmup,
                                    int iters) {
  MachinePeaks m;
  m.bandwidth_gbs = measure_bandwidth(d, warmup, iters);
  m.fp32_gflops = measure_fp32(d, warmup, iters);
  m.hmma_gflops = measure_hmma(d, warmup, iters);
  if (m.bandwidth_gbs > 0.0) {
    m.ridge_fp32 = m.fp32_gflops / m.bandwidth_gbs;
    m.ridge_hmma = m.hmma_gflops / m.bandwidth_gbs;
  }
  return m;
}

inline void write_machine_csv(const char* path, const DeviceInfo& d,
                              const MachinePeaks& m) {
  std::FILE* f = std::fopen(path, "w");
  if (!f) {
    std::fprintf(stderr, "cannot open %s for writing\n", path);
    return;
  }
  std::fprintf(f,
               "gpu_name,cc,sm_count,sm_clock_mhz,mem_clock_mhz,mem_bus_bits,"
               "theoretical_bw_gbs,measured_bw_gbs,measured_fp32_gflops,"
               "measured_hmma_gflops,ridge_fp32,ridge_hmma\n");
  std::fprintf(f, "\"%s\",%d.%d,%d,%.0f,%.0f,%d,%.2f,%.2f,%.2f,%.2f,%.4f,%.4f\n",
               d.name.c_str(), d.cc_major, d.cc_minor, d.sm_count,
               d.clock_khz / 1000.0, d.mem_clock_khz / 1000.0, d.mem_bus_bits,
               d.theoretical_bandwidth_gbs(), m.bandwidth_gbs, m.fp32_gflops,
               m.hmma_gflops, m.ridge_fp32, m.ridge_hmma);
  std::fclose(f);
}

#endif  // SIMT_MACHINE_CUH
