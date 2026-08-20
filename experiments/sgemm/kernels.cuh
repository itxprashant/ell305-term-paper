// ---------------------------------------------------------------------------
// kernels.cuh -- the single-precision matrix-multiply ladder, versions 1-8.
//
// Part of the term paper "The SIMT Bargain" (ELL305, IIT Delhi).
//
// Problem, fixed for every version:
//
//     C  <-  alpha * A * B  +  beta * C
//
// with A of shape M x K, B of shape K x N, C of shape M x N, all row-major and
// all single precision. The study uses square matrices, M = N = K, and
// requires the dimensions to be multiples of the tile sizes; the host asserts
// this rather than paying for boundary predication in the inner loop, because
// the object of study is the steady-state behaviour of the pipeline and not
// edge handling.
//
// The ladder is deliberately monotone in exactly one architectural idea per
// step, so that a measured difference can be attributed to that idea:
//
//   v1  naive, uncoalesced      one output per thread, lanes walk down a column
//   v2  coalesced               same arithmetic, transposed index assignment
//   v3  shared-memory tiled     32x32 tile, reuse staged on chip
//   v4  transposed + padded     A tile stored transposed, row pitch padded
//   v5  register blocked        8x8 accumulators per thread, 128x128 block tile
//   v6  vectorised              128-bit global and shared accesses
//   v7  double buffered         next K-tile prefetched while computing
//   v8  tuned geometry          v7 instantiated over several tile shapes
//
// Version 9 (tensor cores) lives in kernels_wmma.cuh because it changes the
// arithmetic, and version 10 (the vendor library) is called from bench.cu.
// ---------------------------------------------------------------------------
#ifndef SIMT_KERNELS_CUH
#define SIMT_KERNELS_CUH

#include <cuda_runtime.h>

// ===========================================================================
// v1 -- naive, and deliberately uncoalesced.
//
// Lane index runs down the ROW dimension. Within one warp the 32 lanes
// therefore hold 32 different rows and one common column, so:
//   - the read of A is A[row*K + k]: 32 addresses K floats apart, which is one
//     memory transaction per lane;
//   - the read of B is B[k*N + col]: the same address in every lane, a
//     broadcast, which is the cheapest case;
//   - the write of C is C[row*N + col]: again 32 separate transactions.
// This is the spatial-locality failure that Chapter 6 of the paper analyses.
// ===========================================================================
__global__ void sgemm_v1_naive(int M, int N, int K, float alpha,
                               const float* __restrict__ A,
                               const float* __restrict__ B, float beta,
                               float* __restrict__ C) {
  const int row = blockIdx.x * blockDim.x + threadIdx.x;
  const int col = blockIdx.y * blockDim.y + threadIdx.y;
  if (row >= M || col >= N) return;

  float acc = 0.0f;
  for (int k = 0; k < K; ++k) {
    acc += A[row * K + k] * B[k * N + col];
  }
  C[row * N + col] = alpha * acc + beta * C[row * N + col];
}

// ===========================================================================
// v2 -- coalesced index assignment.
//
// Identical arithmetic to v1; only the mapping from thread index to output
// element changes. Now the lane index runs along the COLUMN dimension, so a
// warp reads 32 consecutive elements of B and writes 32 consecutive elements
// of C, while the read of A becomes the broadcast. The arithmetic intensity is
// unchanged, which is the point: this step moves the kernel up the memory roof
// without moving it right.
// ===========================================================================
__global__ void sgemm_v2_coalesced(int M, int N, int K, float alpha,
                                   const float* __restrict__ A,
                                   const float* __restrict__ B, float beta,
                                   float* __restrict__ C) {
  const int col = blockIdx.x * blockDim.x + threadIdx.x;
  const int row = blockIdx.y * blockDim.y + threadIdx.y;
  if (row >= M || col >= N) return;

  float acc = 0.0f;
  for (int k = 0; k < K; ++k) {
    acc += A[row * K + k] * B[k * N + col];
  }
  C[row * N + col] = alpha * acc + beta * C[row * N + col];
}

// ===========================================================================
// v3 -- shared-memory tiling, one output element per thread.
//
// The block cooperatively stages a TS x TS tile of A and of B into shared
// memory, then every thread reads TS pairs out of on-chip memory instead of
// out of DRAM. Each element fetched from global memory is now used TS times,
// so the arithmetic intensity rises by a factor of TS. This is the first step
// that moves the kernel to the right on the Roofline.
//
// Bank behaviour: within a warp threadIdx.y is constant, so As[ty][k] is a
// broadcast and Bs[k][tx] spans 32 consecutive words, one per bank. No
// conflicts, which is why v4 rather than v3 is the padding experiment.
// ===========================================================================
template <int TS>
__global__ void sgemm_v3_tiled(int M, int N, int K, float alpha,
                               const float* __restrict__ A,
                               const float* __restrict__ B, float beta,
                               float* __restrict__ C) {
  __shared__ float As[TS][TS];
  __shared__ float Bs[TS][TS];

  const int tx = threadIdx.x;
  const int ty = threadIdx.y;
  const int col = blockIdx.x * TS + tx;
  const int row = blockIdx.y * TS + ty;

  float acc = 0.0f;
  for (int kt = 0; kt < K; kt += TS) {
    As[ty][tx] = A[row * K + (kt + tx)];
    Bs[ty][tx] = B[(kt + ty) * N + col];
    __syncthreads();

#pragma unroll
    for (int k = 0; k < TS; ++k) {
      acc += As[ty][k] * Bs[k][tx];
    }
    __syncthreads();
  }
  C[row * N + col] = alpha * acc + beta * C[row * N + col];
}

// ===========================================================================
// v4 -- A tile stored transposed, with a padded row pitch.
//
// The register-blocked kernel of v5 wants to read a whole column of the A tile
// for one value of k, which means the tile must be held transposed as
// At[k][m]. Storing it that way turns the cooperative load into a strided
// shared-memory write: lane l writes At[l % TS][...], and with a row pitch of
// exactly TS = 32 words every one of those addresses falls in the same bank,
// giving a 32-way conflict.
//
// PAD is a template parameter precisely so the experiment can be run both
// ways. PAD = 1 makes the pitch 33 words, so consecutive lanes land in
// consecutive banks and the conflict disappears; PAD = 0 reproduces the
// conflict and is reported as a diagnostic row in the results, not as one of
// the ten ladder versions.
// ===========================================================================
template <int TS, int PAD>
__global__ void sgemm_v4_padded(int M, int N, int K, float alpha,
                                const float* __restrict__ A,
                                const float* __restrict__ B, float beta,
                                float* __restrict__ C) {
  __shared__ float At[TS][TS + PAD];  // At[k][m]
  __shared__ float Bs[TS][TS + PAD];  // Bs[k][n]

  const int tx = threadIdx.x;
  const int ty = threadIdx.y;
  const int col = blockIdx.x * TS + tx;
  const int row = blockIdx.y * TS + ty;

  float acc = 0.0f;
  for (int kt = 0; kt < K; kt += TS) {
    // Global reads stay coalesced: lane index varies the fastest-moving index
    // of the global array in both cases.
    At[tx][ty] = A[row * K + (kt + tx)];
    Bs[ty][tx] = B[(kt + ty) * N + col];
    __syncthreads();

#pragma unroll
    for (int k = 0; k < TS; ++k) {
      acc += At[k][ty] * Bs[k][tx];
    }
    __syncthreads();
  }
  C[row * N + col] = alpha * acc + beta * C[row * N + col];
}

// ===========================================================================
// v5 -- register blocking (thread coarsening).
//
// Each thread now owns a TM x TN sub-tile of the output and keeps those
// TM * TN accumulators in registers. Per iteration of the innermost loop it
// loads TM values of A and TN values of B out of shared memory and performs
// TM * TN fused multiply-adds, so the ratio of shared-memory traffic to
// arithmetic falls by roughly a factor of TM * TN / (TM + TN). This is the
// step that Volkov and Demmel identified: registers, not occupancy, are where
// the reuse has to end up.
//
// Layout and index conventions, all compile-time:
//   block tile   BM x BN of C, reduction depth BK
//   threads      (BM * BN) / (TM * TN), viewed as (BN/TN) x (BM/TM)
//   A tile       staged transposed as As[BK][BM + APAD]
//   B tile       staged as Bs[BK][BN]
// APAD removes the bank conflict on the transposed store, exactly as in v4.
//
// The cooperative loads are written as strided for-loops rather than as a
// fixed number of unrolled passes, so that every tile shape used by the v8
// sweep is legal without special-casing.
// ===========================================================================
template <int BM, int BN, int BK, int TM, int TN, int APAD = 4>
__global__ void sgemm_v5_regblock(int M, int N, int K, float alpha,
                                  const float* __restrict__ A,
                                  const float* __restrict__ B, float beta,
                                  float* __restrict__ C) {
  constexpr int kThreads = (BM * BN) / (TM * TN);
  constexpr int kColThreads = BN / TN;
  static_assert(kThreads >= BK, "need at least BK threads to stage the A tile");
  static_assert(kThreads % BK == 0, "thread count must divide the tile depth");

  __shared__ float As[BK][BM + APAD];
  __shared__ float Bs[BK][BN];

  const int tid = threadIdx.x;
  const int blockRow = blockIdx.y * BM;
  const int blockCol = blockIdx.x * BN;

  const int threadRow = tid / kColThreads;  // which TM-row of the block tile
  const int threadCol = tid % kColThreads;  // which TN-column

  // Cooperative-load coordinates.
  const int innerRowA = tid / BK;   // row of the A tile
  const int innerColA = tid % BK;   // depth index within the A tile
  constexpr int strideA = kThreads / BK;

  const int innerRowB = tid / BN;   // depth index within the B tile
  const int innerColB = tid % BN;   // column of the B tile
  constexpr int strideB = (kThreads >= BN) ? (kThreads / BN) : 1;

  float acc[TM][TN];
#pragma unroll
  for (int m = 0; m < TM; ++m)
#pragma unroll
    for (int n = 0; n < TN; ++n) acc[m][n] = 0.0f;

  float regA[TM];
  float regB[TN];

  for (int kt = 0; kt < K; kt += BK) {
    for (int r = innerRowA; r < BM; r += strideA) {
      As[innerColA][r] = A[(blockRow + r) * K + kt + innerColA];
    }
    if (kThreads >= BN) {
      for (int r = innerRowB; r < BK; r += strideB) {
        Bs[r][innerColB] = B[(kt + r) * N + blockCol + innerColB];
      }
    } else {
      // Fewer threads than the tile is wide: walk the columns as well.
      for (int idx = tid; idx < BK * BN; idx += kThreads) {
        const int r = idx / BN;
        const int c = idx % BN;
        Bs[r][c] = B[(kt + r) * N + blockCol + c];
      }
    }
    __syncthreads();

#pragma unroll
    for (int k = 0; k < BK; ++k) {
#pragma unroll
      for (int m = 0; m < TM; ++m) regA[m] = As[k][threadRow * TM + m];
#pragma unroll
      for (int n = 0; n < TN; ++n) regB[n] = Bs[k][threadCol * TN + n];
#pragma unroll
      for (int m = 0; m < TM; ++m)
#pragma unroll
        for (int n = 0; n < TN; ++n) acc[m][n] += regA[m] * regB[n];
    }
    __syncthreads();
  }

#pragma unroll
  for (int m = 0; m < TM; ++m) {
    const int r = blockRow + threadRow * TM + m;
#pragma unroll
    for (int n = 0; n < TN; ++n) {
      const int c = blockCol + threadCol * TN + n;
      C[r * N + c] = alpha * acc[m][n] + beta * C[r * N + c];
    }
  }
}

// ===========================================================================
// v6 -- 128-bit accesses.
//
// Same blocking as v5. Two changes:
//   - global loads use float4, so one instruction moves 16 bytes per lane and
//     a warp requests 512 contiguous bytes;
//   - the shared-memory reads that fill regA and regB use float4, which both
//     quarters the number of shared-memory instructions and removes the
//     residual conflicts that the scalar reads of v5 suffer when consecutive
//     thread columns are TN words apart.
// Requires BK and BN to be multiples of four, and TM and TN likewise, which is
// checked at compile time.
// ===========================================================================
template <int BM, int BN, int BK, int TM, int TN, int APAD = 4>
__global__ void sgemm_v6_vectorised(int M, int N, int K, float alpha,
                                    const float* __restrict__ A,
                                    const float* __restrict__ B, float beta,
                                    float* __restrict__ C) {
  static_assert(BK % 4 == 0, "BK must be a multiple of 4 for 128-bit loads");
  static_assert(BN % 4 == 0, "BN must be a multiple of 4 for 128-bit loads");
  static_assert(TM % 4 == 0, "TM must be a multiple of 4");
  static_assert(TN % 4 == 0, "TN must be a multiple of 4");
  static_assert((BM + APAD) % 4 == 0, "padded pitch must keep 16-byte alignment");

  constexpr int kThreads = (BM * BN) / (TM * TN);
  constexpr int kColThreads = BN / TN;

  __shared__ float As[BK][BM + APAD];
  __shared__ float Bs[BK][BN];

  const int tid = threadIdx.x;
  const int blockRow = blockIdx.y * BM;
  const int blockCol = blockIdx.x * BN;
  const int threadRow = tid / kColThreads;
  const int threadCol = tid % kColThreads;

  // One float4 of A covers four depth indices of one row.
  constexpr int kA4 = BK / 4;
  const int innerRowA = tid / kA4;
  const int innerColA4 = tid % kA4;
  constexpr int strideA = kThreads / kA4;

  // One float4 of B covers four columns of one depth index.
  constexpr int kB4 = BN / 4;
  const int innerRowB = tid / kB4;
  const int innerColB4 = tid % kB4;
  constexpr int strideB = (kThreads >= kB4) ? (kThreads / kB4) : 1;

  float acc[TM][TN];
#pragma unroll
  for (int m = 0; m < TM; ++m)
#pragma unroll
    for (int n = 0; n < TN; ++n) acc[m][n] = 0.0f;

  float regA[TM];
  float regB[TN];

  for (int kt = 0; kt < K; kt += BK) {
    for (int r = innerRowA; r < BM; r += strideA) {
      const float4 v = *reinterpret_cast<const float4*>(
          &A[(blockRow + r) * K + kt + innerColA4 * 4]);
      As[innerColA4 * 4 + 0][r] = v.x;
      As[innerColA4 * 4 + 1][r] = v.y;
      As[innerColA4 * 4 + 2][r] = v.z;
      As[innerColA4 * 4 + 3][r] = v.w;
    }
    for (int r = innerRowB; r < BK; r += strideB) {
      const float4 v = *reinterpret_cast<const float4*>(
          &B[(kt + r) * N + blockCol + innerColB4 * 4]);
      *reinterpret_cast<float4*>(&Bs[r][innerColB4 * 4]) = v;
    }
    __syncthreads();

#pragma unroll
    for (int k = 0; k < BK; ++k) {
#pragma unroll
      for (int m = 0; m < TM; m += 4) {
        *reinterpret_cast<float4*>(&regA[m]) =
            *reinterpret_cast<const float4*>(&As[k][threadRow * TM + m]);
      }
#pragma unroll
      for (int n = 0; n < TN; n += 4) {
        *reinterpret_cast<float4*>(&regB[n]) =
            *reinterpret_cast<const float4*>(&Bs[k][threadCol * TN + n]);
      }
#pragma unroll
      for (int m = 0; m < TM; ++m)
#pragma unroll
        for (int n = 0; n < TN; ++n) acc[m][n] += regA[m] * regB[n];
    }
    __syncthreads();
  }

#pragma unroll
  for (int m = 0; m < TM; ++m) {
    const int r = blockRow + threadRow * TM + m;
#pragma unroll
    for (int n = 0; n < TN; n += 4) {
      const int c = blockCol + threadCol * TN + n;
      float4 old = *reinterpret_cast<float4*>(&C[r * N + c]);
      old.x = alpha * acc[m][n + 0] + beta * old.x;
      old.y = alpha * acc[m][n + 1] + beta * old.y;
      old.z = alpha * acc[m][n + 2] + beta * old.z;
      old.w = alpha * acc[m][n + 3] + beta * old.w;
      *reinterpret_cast<float4*>(&C[r * N + c]) = old;
    }
  }
}

// ===========================================================================
// v7 -- double buffering.
//
// v6 alternates between a global-memory phase and an arithmetic phase, with a
// barrier between them, so the memory latency of the next tile is exposed. v7
// keeps two shared buffers and one register staging set: while the arithmetic
// for tile t proceeds out of buffer cur, the global loads for tile t+1 are
// already in flight into registers, and are committed to buffer nxt afterwards.
// Only one barrier per iteration is needed, because no thread ever reads the
// buffer another thread is writing.
//
// This doubles the shared-memory footprint, which is exactly the occupancy
// trade the paper analyses: latency hiding bought with capacity.
// ===========================================================================
template <int BM, int BN, int BK, int TM, int TN, int APAD = 4>
__global__ void sgemm_v7_doublebuffered(int M, int N, int K, float alpha,
                                        const float* __restrict__ A,
                                        const float* __restrict__ B,
                                        float beta, float* __restrict__ C) {
  static_assert(BK % 4 == 0, "BK must be a multiple of 4 for 128-bit loads");
  static_assert(BN % 4 == 0, "BN must be a multiple of 4 for 128-bit loads");
  static_assert(TM % 4 == 0, "TM must be a multiple of 4");
  static_assert(TN % 4 == 0, "TN must be a multiple of 4");
  static_assert((BM + APAD) % 4 == 0, "padded pitch must keep 16-byte alignment");

  constexpr int kThreads = (BM * BN) / (TM * TN);
  constexpr int kColThreads = BN / TN;
  constexpr int kA4 = BK / 4;
  constexpr int kB4 = BN / 4;
  constexpr int strideA = kThreads / kA4;
  constexpr int strideB = (kThreads >= kB4) ? (kThreads / kB4) : 1;
  // Number of float4 staging registers each thread needs per tile.
  constexpr int kLoadsA = (BM + strideA - 1) / strideA;
  constexpr int kLoadsB = (BK + strideB - 1) / strideB;

  __shared__ float As[2][BK][BM + APAD];
  __shared__ float Bs[2][BK][BN];

  const int tid = threadIdx.x;
  const int blockRow = blockIdx.y * BM;
  const int blockCol = blockIdx.x * BN;
  const int threadRow = tid / kColThreads;
  const int threadCol = tid % kColThreads;

  const int innerRowA = tid / kA4;
  const int innerColA4 = tid % kA4;
  const int innerRowB = tid / kB4;
  const int innerColB4 = tid % kB4;

  float4 stageA[kLoadsA > 0 ? kLoadsA : 1];
  float4 stageB[kLoadsB > 0 ? kLoadsB : 1];

  float acc[TM][TN];
#pragma unroll
  for (int m = 0; m < TM; ++m)
#pragma unroll
    for (int n = 0; n < TN; ++n) acc[m][n] = 0.0f;

  float regA[TM];
  float regB[TN];

  // Prologue: fetch tile 0 straight into buffer 0.
  {
    for (int r = innerRowA; r < BM; r += strideA) {
      const float4 v = *reinterpret_cast<const float4*>(
          &A[(blockRow + r) * K + innerColA4 * 4]);
      As[0][innerColA4 * 4 + 0][r] = v.x;
      As[0][innerColA4 * 4 + 1][r] = v.y;
      As[0][innerColA4 * 4 + 2][r] = v.z;
      As[0][innerColA4 * 4 + 3][r] = v.w;
    }
    for (int r = innerRowB; r < BK; r += strideB) {
      const float4 v = *reinterpret_cast<const float4*>(
          &B[r * N + blockCol + innerColB4 * 4]);
      *reinterpret_cast<float4*>(&Bs[0][r][innerColB4 * 4]) = v;
    }
  }
  __syncthreads();

  int buf = 0;
  for (int kt = 0; kt < K; kt += BK) {
    const int next_kt = kt + BK;
    const bool has_next = (next_kt < K);

    // Issue the global loads for the next tile before doing the arithmetic for
    // this one, so the two overlap.
    if (has_next) {
      int i = 0;
      for (int r = innerRowA; r < BM; r += strideA, ++i) {
        stageA[i] = *reinterpret_cast<const float4*>(
            &A[(blockRow + r) * K + next_kt + innerColA4 * 4]);
      }
      int j = 0;
      for (int r = innerRowB; r < BK; r += strideB, ++j) {
        stageB[j] = *reinterpret_cast<const float4*>(
            &B[(next_kt + r) * N + blockCol + innerColB4 * 4]);
      }
    }

#pragma unroll
    for (int k = 0; k < BK; ++k) {
#pragma unroll
      for (int m = 0; m < TM; m += 4) {
        *reinterpret_cast<float4*>(&regA[m]) =
            *reinterpret_cast<const float4*>(&As[buf][k][threadRow * TM + m]);
      }
#pragma unroll
      for (int n = 0; n < TN; n += 4) {
        *reinterpret_cast<float4*>(&regB[n]) =
            *reinterpret_cast<const float4*>(&Bs[buf][k][threadCol * TN + n]);
      }
#pragma unroll
      for (int m = 0; m < TM; ++m)
#pragma unroll
        for (int n = 0; n < TN; ++n) acc[m][n] += regA[m] * regB[n];
    }

    if (has_next) {
      const int nxt = buf ^ 1;
      int i = 0;
      for (int r = innerRowA; r < BM; r += strideA, ++i) {
        As[nxt][innerColA4 * 4 + 0][r] = stageA[i].x;
        As[nxt][innerColA4 * 4 + 1][r] = stageA[i].y;
        As[nxt][innerColA4 * 4 + 2][r] = stageA[i].z;
        As[nxt][innerColA4 * 4 + 3][r] = stageA[i].w;
      }
      int j = 0;
      for (int r = innerRowB; r < BK; r += strideB, ++j) {
        *reinterpret_cast<float4*>(&Bs[nxt][r][innerColB4 * 4]) = stageB[j];
      }
      buf = nxt;
    }
    __syncthreads();
  }

#pragma unroll
  for (int m = 0; m < TM; ++m) {
    const int r = blockRow + threadRow * TM + m;
#pragma unroll
    for (int n = 0; n < TN; n += 4) {
      const int c = blockCol + threadCol * TN + n;
      float4 old = *reinterpret_cast<float4*>(&C[r * N + c]);
      old.x = alpha * acc[m][n + 0] + beta * old.x;
      old.y = alpha * acc[m][n + 1] + beta * old.y;
      old.z = alpha * acc[m][n + 2] + beta * old.z;
      old.w = alpha * acc[m][n + 3] + beta * old.w;
      *reinterpret_cast<float4*>(&C[r * N + c]) = old;
    }
  }
}

#endif  // SIMT_KERNELS_CUH
