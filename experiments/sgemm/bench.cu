// ---------------------------------------------------------------------------
// bench.cu -- driver for the SGEMM optimisation study.
//
// Part of the term paper "The SIMT Bargain" (ELL305, IIT Delhi).
//
// Runs the ten-version ladder (plus a few labelled diagnostic variants) over
// one or more problem sizes, verifies every version against the vendor library
// result, and writes one CSV row per (size, version). The LaTeX tables and
// plots in Chapter 8 of the paper are generated from that CSV by
// make_tables.py, so no measured number is ever typed into the paper by hand.
//
// Conventions
//   * alpha = 1 and beta = 0. With beta zero the kernel is idempotent, so
//     repeated timing runs do not accumulate into C and drift; the load of C
//     is still issued, so the traffic model that counts it stays honest.
//   * matrices are square and their dimension is a multiple of every tile size
//     used, which the driver asserts.
//   * the two naive versions are given fewer timing repetitions at large sizes
//     because they are three orders of magnitude slower than the tuned ones;
//     the repetition count is recorded per row.
//
// Usage
//   ./bench --sizes 1024,2048,4096 --iters 20 --warmup 3 \
//           --csv results.csv --machine machine.csv
// ---------------------------------------------------------------------------

#include <cublas_v2.h>
#include <cuda_fp16.h>
#include <cuda_runtime.h>

#include <cstring>
#include <functional>
#include <random>
#include <string>
#include <vector>

#include "common.cuh"
#include "kernels.cuh"
#include "kernels_wmma.cuh"
#include "machine.cuh"

#define CUBLAS_CHECK(call)                                                    \
  do {                                                                        \
    cublasStatus_t st_ = (call);                                              \
    if (st_ != CUBLAS_STATUS_SUCCESS) {                                       \
      std::fprintf(stderr, "cuBLAS error %s:%d: status %d\n", __FILE__,       \
                   __LINE__, static_cast<int>(st_));                          \
      std::exit(EXIT_FAILURE);                                                \
    }                                                                         \
  } while (0)

namespace {

// Tile geometries explored by the version-8 sweep. Every entry must satisfy
// the compile-time constraints of the templated kernels.
struct Geometry {
  int BM, BN, BK, TM, TN;
  const char* name;
};

constexpr int kDivisor = 128;  // sizes must be a multiple of the largest BM/BN

struct Options {
  std::vector<int> sizes{1024, 2048, 4096};
  int iters = 20;
  int warmup = 3;
  int iters_slow = 5;
  std::string csv = "results.csv";
  std::string machine_csv = "machine.csv";
  bool skip_machine = false;
  bool skip_naive = false;
};

std::vector<int> parse_int_list(const char* s) {
  std::vector<int> out;
  std::string cur;
  for (const char* p = s;; ++p) {
    if (*p == ',' || *p == '\0') {
      if (!cur.empty()) out.push_back(std::atoi(cur.c_str()));
      cur.clear();
      if (*p == '\0') break;
    } else {
      cur.push_back(*p);
    }
  }
  return out;
}

Options parse_args(int argc, char** argv) {
  Options o;
  for (int i = 1; i < argc; ++i) {
    const std::string a = argv[i];
    auto next = [&]() -> const char* {
      if (i + 1 >= argc) {
        std::fprintf(stderr, "missing value for %s\n", a.c_str());
        std::exit(EXIT_FAILURE);
      }
      return argv[++i];
    };
    if (a == "--sizes") {
      o.sizes = parse_int_list(next());
    } else if (a == "--iters") {
      o.iters = std::atoi(next());
    } else if (a == "--warmup") {
      o.warmup = std::atoi(next());
    } else if (a == "--iters-slow") {
      o.iters_slow = std::atoi(next());
    } else if (a == "--csv") {
      o.csv = next();
    } else if (a == "--machine") {
      o.machine_csv = next();
    } else if (a == "--skip-machine") {
      o.skip_machine = true;
    } else if (a == "--skip-naive") {
      o.skip_naive = true;
    } else if (a == "--help" || a == "-h") {
      std::printf(
          "usage: bench [--sizes 1024,2048,4096] [--iters 20] [--warmup 3]\n"
          "             [--iters-slow 5] [--csv results.csv]\n"
          "             [--machine machine.csv] [--skip-machine] "
          "[--skip-naive]\n");
      std::exit(EXIT_SUCCESS);
    } else {
      std::fprintf(stderr, "unknown argument: %s\n", a.c_str());
      std::exit(EXIT_FAILURE);
    }
  }
  return o;
}

void fill_random(std::vector<float>& v, unsigned seed) {
  std::mt19937 rng(seed);
  std::uniform_real_distribution<float> dist(-1.0f, 1.0f);
  for (float& x : v) x = dist(rng);
}

}  // namespace

int main(int argc, char** argv) {
  const Options opt = parse_args(argc, argv);

  const DeviceInfo dev = query_device(0);
  print_device(dev);
  std::printf("\n");

  if (dev.cc_major < 7) {
    std::printf(
        "note: compute capability %d.%d has no matrix unit; version 9 will be "
        "skipped\n\n",
        dev.cc_major, dev.cc_minor);
  }

  // ------------------------------------------------------------------
  // Machine characterisation: the two measured Roofline ceilings.
  // ------------------------------------------------------------------
  if (!opt.skip_machine) {
    std::printf("measuring machine ceilings ...\n");
    const MachinePeaks m = measure_machine(dev, opt.warmup, opt.iters);
    std::printf("  measured bandwidth      : %.1f GB/s (%.0f%% of theoretical %.1f)\n",
                m.bandwidth_gbs,
                100.0 * m.bandwidth_gbs / dev.theoretical_bandwidth_gbs(),
                dev.theoretical_bandwidth_gbs());
    std::printf("  measured fp32 fma peak  : %.1f GFLOP/s\n", m.fp32_gflops);
    if (m.hmma_gflops > 0.0) {
      std::printf("  measured matrix peak    : %.1f GFLOP/s\n", m.hmma_gflops);
    }
    std::printf("  ridge point (fp32)      : %.2f FLOP/byte\n", m.ridge_fp32);
    write_machine_csv(opt.machine_csv.c_str(), dev, m);
    std::printf("  wrote %s\n\n", opt.machine_csv.c_str());
  }

  std::FILE* csv = std::fopen(opt.csv.c_str(), "w");
  if (!csv) {
    std::fprintf(stderr, "cannot open %s for writing\n", opt.csv.c_str());
    return EXIT_FAILURE;
  }
  std::fputs(csv_header(), csv);

  cublasHandle_t blas;
  CUBLAS_CHECK(cublasCreate(&blas));

  const float alpha = 1.0f;
  const float beta = 0.0f;

  for (int N : opt.sizes) {
    if (N % kDivisor != 0) {
      std::fprintf(stderr,
                   "size %d is not a multiple of %d; the tiled kernels assume "
                   "exact division, so this size is skipped\n",
                   N, kDivisor);
      continue;
    }
    const int M = N, K = N;
    const size_t elems = static_cast<size_t>(N) * N;
    const size_t bytes = elems * sizeof(float);

    std::printf("=== N = %d ===\n", N);

    std::vector<float> hA(elems), hB(elems), hRef(elems), hGot(elems);
    fill_random(hA, 1234u + N);
    fill_random(hB, 5678u + N);

    float *dA = nullptr, *dB = nullptr, *dC = nullptr, *dRef = nullptr;
    CUDA_CHECK(cudaMalloc(&dA, bytes));
    CUDA_CHECK(cudaMalloc(&dB, bytes));
    CUDA_CHECK(cudaMalloc(&dC, bytes));
    CUDA_CHECK(cudaMalloc(&dRef, bytes));
    CUDA_CHECK(cudaMemcpy(dA, hA.data(), bytes, cudaMemcpyHostToDevice));
    CUDA_CHECK(cudaMemcpy(dB, hB.data(), bytes, cudaMemcpyHostToDevice));
    CUDA_CHECK(cudaMemset(dC, 0, bytes));

    // Half-precision copies for version 9, converted once outside any timed
    // region so that the measurement is of the matrix multiply alone.
    __half *dAh = nullptr, *dBh = nullptr;
    if (dev.cc_major >= 7) {
      CUDA_CHECK(cudaMalloc(&dAh, elems * sizeof(__half)));
      CUDA_CHECK(cudaMalloc(&dBh, elems * sizeof(__half)));
      const int t = 256;
      const int b = static_cast<int>((elems + t - 1) / t);
      convert_f32_to_f16<<<b, t>>>(dA, dAh, static_cast<long long>(elems));
      convert_f32_to_f16<<<b, t>>>(dB, dBh, static_cast<long long>(elems));
      CUDA_CHECK_LAST();
      CUDA_CHECK(cudaDeviceSynchronize());
    }

    // ----------------------------------------------------------------
    // Reference: the vendor library. cuBLAS is column-major, so computing a
    // row-major product C = A*B is expressed by asking for the product of the
    // transposes in the opposite order, which needs no data movement.
    // ----------------------------------------------------------------
    auto launch_cublas = [&](float* out) {
      CUBLAS_CHECK(cublasSgemm(blas, CUBLAS_OP_N, CUBLAS_OP_N, N, M, K, &alpha,
                               dB, N, dA, K, &beta, out, N));
    };
    CUDA_CHECK(cudaMemset(dRef, 0, bytes));
    launch_cublas(dRef);
    CUDA_CHECK(cudaDeviceSynchronize());
    CUDA_CHECK(cudaMemcpy(hRef.data(), dRef, bytes, cudaMemcpyDeviceToHost));

    // ----------------------------------------------------------------
    // One entry per row of the results table.
    // ----------------------------------------------------------------
    struct Case {
      int version;
      std::string label;
      std::string precision;
      int BM, BN;              // for the traffic model
      int ab_bytes;            // 4 for single precision, 2 for half
      int threads;             // threads per block, for the occupancy query
      const void* kernel;      // kernel entry point, for the occupancy query
      size_t dyn_smem;
      double tol;
      bool slow;
      std::function<void()> launch;
    };

    std::vector<Case> cases;

    // --- v1, v2 -------------------------------------------------------
    {
      dim3 blk(32, 32);
      dim3 grd1((M + 31) / 32, (N + 31) / 32);  // lane index runs down rows
      dim3 grd2((N + 31) / 32, (M + 31) / 32);  // lane index runs along columns
      if (!opt.skip_naive) {
        cases.push_back({1, "naive, uncoalesced", "fp32", 1, 1, 4, 1024,
                         reinterpret_cast<const void*>(&sgemm_v1_naive), 0,
                         1e-4, true, [=] {
                           sgemm_v1_naive<<<grd1, blk>>>(M, N, K, alpha, dA, dB,
                                                         beta, dC);
                         }});
        cases.push_back({2, "coalesced index map", "fp32", 1, 1, 4, 1024,
                         reinterpret_cast<const void*>(&sgemm_v2_coalesced), 0,
                         1e-4, true, [=] {
                           sgemm_v2_coalesced<<<grd2, blk>>>(M, N, K, alpha, dA,
                                                             dB, beta, dC);
                         }});
      }
    }

    // --- v3, v4 and the unpadded diagnostic ---------------------------
    {
      constexpr int TS = 32;
      dim3 blk(TS, TS);
      dim3 grd(N / TS, M / TS);
      cases.push_back(
          {3, "shared-memory tiled 32x32", "fp32", TS, TS, 4, TS * TS,
           reinterpret_cast<const void*>(&sgemm_v3_tiled<TS>), 0, 1e-4, false,
           [=] {
             sgemm_v3_tiled<TS><<<grd, blk>>>(M, N, K, alpha, dA, dB, beta, dC);
           }});
      cases.push_back(
          {4, "transposed A tile, padded", "fp32", TS, TS, 4, TS * TS,
           reinterpret_cast<const void*>(&sgemm_v4_padded<TS, 1>), 0, 1e-4,
           false, [=] {
             sgemm_v4_padded<TS, 1>
                 <<<grd, blk>>>(M, N, K, alpha, dA, dB, beta, dC);
           }});
      // Diagnostic: identical kernel with the padding removed, so the cost of
      // a 32-way shared-memory bank conflict can be measured directly.
      cases.push_back(
          {41, "transposed A tile, unpadded (diagnostic)", "fp32", TS, TS, 4,
           TS * TS, reinterpret_cast<const void*>(&sgemm_v4_padded<TS, 0>), 0,
           1e-4, false, [=] {
             sgemm_v4_padded<TS, 0>
                 <<<grd, blk>>>(M, N, K, alpha, dA, dB, beta, dC);
           }});
    }

    // --- v5, v6, v7 at the reference geometry --------------------------
    {
      constexpr int BM = 128, BN = 128, BK = 8, TM = 8, TN = 8;
      constexpr int kThreads = (BM * BN) / (TM * TN);
      dim3 blk(kThreads);
      dim3 grd(N / BN, M / BM);
      cases.push_back(
          {5, "register blocked 128x128x8, 8x8", "fp32", BM, BN, 4, kThreads,
           reinterpret_cast<const void*>(
               &sgemm_v5_regblock<BM, BN, BK, TM, TN>),
           0, 1e-4, false, [=] {
             sgemm_v5_regblock<BM, BN, BK, TM, TN>
                 <<<grd, blk>>>(M, N, K, alpha, dA, dB, beta, dC);
           }});
      cases.push_back(
          {6, "vectorised 128-bit accesses", "fp32", BM, BN, 4, kThreads,
           reinterpret_cast<const void*>(
               &sgemm_v6_vectorised<BM, BN, BK, TM, TN>),
           0, 1e-4, false, [=] {
             sgemm_v6_vectorised<BM, BN, BK, TM, TN>
                 <<<grd, blk>>>(M, N, K, alpha, dA, dB, beta, dC);
           }});
      cases.push_back(
          {7, "double buffered", "fp32", BM, BN, 4, kThreads,
           reinterpret_cast<const void*>(
               &sgemm_v7_doublebuffered<BM, BN, BK, TM, TN>),
           0, 1e-4, false, [=] {
             sgemm_v7_doublebuffered<BM, BN, BK, TM, TN>
                 <<<grd, blk>>>(M, N, K, alpha, dA, dB, beta, dC);
           }});
    }

    // --- v8: the geometry sweep, recorded as diagnostics 81..84 -------
    // The best of these is re-recorded as version 8 after the sweep.
#define SWEEP_CASE(id, bm, bn, bk, tm, tn)                                    \
  {                                                                           \
    constexpr int BM = bm, BN = bn, BK = bk, TM = tm, TN = tn;                \
    constexpr int kThreads = (BM * BN) / (TM * TN);                           \
    dim3 blk(kThreads);                                                       \
    dim3 grd(N / BN, M / BM);                                                 \
    cases.push_back(                                                          \
        {id, "sweep " #bm "x" #bn "x" #bk ", " #tm "x" #tn, "fp32", BM, BN, 4,\
         kThreads,                                                            \
         reinterpret_cast<const void*>(                                       \
             &sgemm_v7_doublebuffered<BM, BN, BK, TM, TN>),                   \
         0, 1e-4, false, [=] {                                                \
           sgemm_v7_doublebuffered<BM, BN, BK, TM, TN>                        \
               <<<grd, blk>>>(M, N, K, alpha, dA, dB, beta, dC);              \
         }});                                                                 \
  }

    SWEEP_CASE(81, 128, 128, 8, 8, 8)
    SWEEP_CASE(82, 128, 64, 8, 8, 4)
    SWEEP_CASE(83, 64, 64, 8, 4, 4)
    SWEEP_CASE(84, 128, 128, 16, 8, 8)
#undef SWEEP_CASE

    // --- v9: matrix unit ----------------------------------------------
    if (dev.cc_major >= 7) {
      using namespace simt_wmma;
      dim3 blk(kThreads);
      dim3 grd(N / BN, M / BM);
      cases.push_back({9, "tensor core, fp16 in / fp32 accumulate", "fp16_fp32",
                       BM, BN, 2, kThreads,
                       reinterpret_cast<const void*>(&sgemm_v9_wmma), 0, 2e-2,
                       false, [=] {
                         sgemm_v9_wmma<<<grd, blk>>>(M, N, K, alpha, dAh, dBh,
                                                     beta, dC);
                       }});
    }

    // --- v10: the vendor library --------------------------------------
    // No kernel pointer exists for a library call, so the occupancy fields are
    // left at zero and the paper says so.
    cases.push_back({10, "cuBLAS SGEMM", "fp32", 128, 128, 4, 0, nullptr, 0,
                     1e-5, false, [=] { launch_cublas(dC); }});

    if (dev.cc_major >= 7) {
      cases.push_back(
          {101, "cuBLAS GemmEx, fp16 in / fp32 compute (diagnostic)",
           "fp16_fp32", 128, 128, 2, 0, nullptr, 0, 2e-2, false, [=] {
             CUBLAS_CHECK(cublasGemmEx(
                 blas, CUBLAS_OP_N, CUBLAS_OP_N, N, M, K, &alpha, dBh,
                 CUDA_R_16F, N, dAh, CUDA_R_16F, K, &beta, dC, CUDA_R_32F, N,
                 CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT_TENSOR_OP));
           }});
    }

    // ----------------------------------------------------------------
    // Run everything.
    // ----------------------------------------------------------------
    double best_sweep_gflops = 0.0;
    const Case* best_sweep = nullptr;

    for (const Case& c : cases) {
      const int iters =
          (c.slow && N >= 2048) ? opt.iters_slow : opt.iters;

      CUDA_CHECK(cudaMemset(dC, 0, bytes));
      Timing t = time_kernel(c.launch, opt.warmup, iters);

      CUDA_CHECK(cudaMemcpy(hGot.data(), dC, bytes, cudaMemcpyDeviceToHost));
      ErrorReport err = compare(hGot, hRef, c.tol);

      Row r;
      r.N = N;
      r.version = c.version;
      r.label = c.label;
      r.precision = c.precision;
      r.t = t;
      r.cost = cost_model(N, c.BM, c.BN, c.ab_bytes, 4);
      r.err = err;
      if (c.kernel != nullptr) {
        r.facts = launch_facts(c.kernel, c.threads, c.dyn_smem, dev);
      } else {
        r.facts.threads_per_block = 0;
      }

      const double gf = gflops_of(r.cost.flops, t.median_ms);
      std::printf(
          "  v%-3d %-46s %9.3f ms  %8.1f GFLOP/s  occ %5.1f%%  regs %3d  "
          "err %.2e %s\n",
          c.version, c.label.c_str(), t.median_ms, gf, r.facts.occupancy,
          r.facts.regs_per_thread, err.rel_fro, err.pass ? "ok" : "FAIL");

      write_row(csv, dev, r);

      if (c.version >= 81 && c.version <= 89 && gf > best_sweep_gflops) {
        best_sweep_gflops = gf;
        best_sweep = &c;
      }
    }

    // Re-record the winner of the sweep as version 8 of the ladder, so the
    // ladder has a well-defined entry for "tuned geometry".
    if (best_sweep != nullptr) {
      CUDA_CHECK(cudaMemset(dC, 0, bytes));
      Timing t = time_kernel(best_sweep->launch, opt.warmup, opt.iters);
      CUDA_CHECK(cudaMemcpy(hGot.data(), dC, bytes, cudaMemcpyDeviceToHost));
      ErrorReport err = compare(hGot, hRef, best_sweep->tol);

      Row r;
      r.N = N;
      r.version = 8;
      r.label = std::string("tuned geometry: ") + best_sweep->label;
      r.precision = best_sweep->precision;
      r.t = t;
      r.cost = cost_model(N, best_sweep->BM, best_sweep->BN,
                          best_sweep->ab_bytes, 4);
      r.err = err;
      r.facts = launch_facts(best_sweep->kernel, best_sweep->threads,
                             best_sweep->dyn_smem, dev);
      std::printf("  v8   %-46s %9.3f ms  %8.1f GFLOP/s\n", r.label.c_str(),
                  t.median_ms, gflops_of(r.cost.flops, t.median_ms));
      write_row(csv, dev, r);
    }

    std::printf("\n");

    if (dAh) CUDA_CHECK(cudaFree(dAh));
    if (dBh) CUDA_CHECK(cudaFree(dBh));
    CUDA_CHECK(cudaFree(dA));
    CUDA_CHECK(cudaFree(dB));
    CUDA_CHECK(cudaFree(dC));
    CUDA_CHECK(cudaFree(dRef));
  }

  CUBLAS_CHECK(cublasDestroy(blas));
  std::fclose(csv);
  std::printf("wrote %s\n", opt.csv.c_str());
  return EXIT_SUCCESS;
}
