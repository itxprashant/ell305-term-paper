// ---------------------------------------------------------------------------
// kernels_wmma.cuh -- version 9 of the ladder: matrix multiply on tensor cores.
//
// Part of the term paper "The SIMT Bargain" (ELL305, IIT Delhi).
//
// IMPORTANT SEMANTIC NOTE, which the paper states in the text as well: this
// kernel does NOT compute the same function as versions 1-8. The multiplicands
// are rounded to binary16 before the product is formed, while the accumulation
// remains binary32. It is therefore compared against the single-precision
// reference under a deliberately looser tolerance, and its result is reported
// as a different computation that happens to be an acceptable substitute for
// many applications, not as a faster way of computing the same thing.
//
// Structure. One block of four warps computes a 64 x 64 tile of C. Warp w owns
// rows [16w, 16w+16) of that tile and all 64 columns, so it holds four
// accumulator fragments of shape 16 x 16. The K loop advances in steps of 16;
// each step stages a 64 x 16 tile of A and a 16 x 64 tile of B in shared
// memory, and every warp then issues four matrix multiply-accumulate
// instructions out of that staged data.
//
// Shared-memory pitches are padded to remove bank conflicts, but the padding
// is chosen to keep every row start a multiple of eight halves, because the
// fragment load instruction requires 128-bit alignment.
// ---------------------------------------------------------------------------
#ifndef SIMT_KERNELS_WMMA_CUH
#define SIMT_KERNELS_WMMA_CUH

#include <cuda_runtime.h>
#include <cuda_fp16.h>
#include <mma.h>

namespace simt_wmma {

// Fragment geometry mandated by the instruction.
constexpr int WMMA_M = 16;
constexpr int WMMA_N = 16;
constexpr int WMMA_K = 16;

// Block tile: 64 x 64 of C, staged 16 deep.
constexpr int BM = 64;
constexpr int BN = 64;
constexpr int BK = 16;
constexpr int kWarps = 4;                    // one per 16 rows of the tile
constexpr int kThreads = kWarps * 32;        // 128 threads per block
constexpr int kFragsN = BN / WMMA_N;         // 4 column fragments per warp

// Padded pitches: multiples of eight halves, so the 128-bit alignment
// requirement of the fragment loads holds for every row.
constexpr int LDA = BK + 8;   // 24 halves
constexpr int LDB = BN + 8;   // 72 halves

}  // namespace simt_wmma

// Converts a single-precision matrix to binary16 once, outside the timed
// region, so that the measurement covers the matrix multiply and not the
// format conversion.
__global__ void convert_f32_to_f16(const float* __restrict__ src,
                                   __half* __restrict__ dst, long long n) {
  const long long i =
      static_cast<long long>(blockIdx.x) * blockDim.x + threadIdx.x;
  if (i < n) dst[i] = __float2half(src[i]);
}

__global__ void sgemm_v9_wmma(int M, int N, int K, float alpha,
                              const __half* __restrict__ A,
                              const __half* __restrict__ B, float beta,
                              float* __restrict__ C) {
#if !defined(__CUDA_ARCH__) || __CUDA_ARCH__ >= 700
  using namespace nvcuda;
  using namespace simt_wmma;

  __shared__ __half As[BM][LDA];  // 64 x 16 tile of A, row-major, padded
  __shared__ __half Bs[BK][LDB];  // 16 x 64 tile of B, row-major, padded

  const int tid = threadIdx.x;
  const int warpId = tid / 32;
  const int blockRow = blockIdx.y * BM;
  const int blockCol = blockIdx.x * BN;

  wmma::fragment<wmma::accumulator, WMMA_M, WMMA_N, WMMA_K, float>
      acc[kFragsN];
#pragma unroll
  for (int j = 0; j < kFragsN; ++j) wmma::fill_fragment(acc[j], 0.0f);

  for (int kt = 0; kt < K; kt += BK) {
    // Stage A: BM * BK = 1024 halves across 128 threads, eight each. Lane
    // index varies the depth coordinate, which is contiguous in a row-major A,
    // so the global reads are coalesced in groups of sixteen halves.
    for (int idx = tid; idx < BM * BK; idx += kThreads) {
      const int r = idx / BK;
      const int c = idx % BK;
      As[r][c] = A[(blockRow + r) * K + kt + c];
    }
    // Stage B: BK * BN = 1024 halves, eight each, lane index along the column
    // coordinate which is contiguous in a row-major B.
    for (int idx = tid; idx < BK * BN; idx += kThreads) {
      const int r = idx / BN;
      const int c = idx % BN;
      Bs[r][c] = B[(kt + r) * N + blockCol + c];
    }
    __syncthreads();

    wmma::fragment<wmma::matrix_a, WMMA_M, WMMA_N, WMMA_K, __half,
                   wmma::row_major>
        fragA;
    wmma::fragment<wmma::matrix_b, WMMA_M, WMMA_N, WMMA_K, __half,
                   wmma::row_major>
        fragB;

    wmma::load_matrix_sync(fragA, &As[warpId * WMMA_M][0], LDA);
#pragma unroll
    for (int j = 0; j < kFragsN; ++j) {
      wmma::load_matrix_sync(fragB, &Bs[0][j * WMMA_N], LDB);
      wmma::mma_sync(acc[j], fragA, fragB, acc[j]);
    }
    __syncthreads();
  }

  // Epilogue. Each warp owns a distinct 16-row slab of a block-wide staging
  // buffer, so the fragment stores need no serialisation. The buffer is then
  // drained cooperatively, which keeps the write to C coalesced and lets the
  // scaling by alpha and beta be applied as ordinary elementwise arithmetic.
  __shared__ float Cs[BM][BN];

#pragma unroll
  for (int j = 0; j < kFragsN; ++j) {
    wmma::store_matrix_sync(&Cs[warpId * WMMA_M][j * WMMA_N], acc[j], BN,
                            wmma::mem_row_major);
  }
  __syncthreads();

  for (int idx = tid; idx < BM * BN; idx += kThreads) {
    const int r = idx / BN;
    const int c = idx % BN;
    const int gr = blockRow + r;
    const int gc = blockCol + c;
    C[gr * N + gc] = alpha * Cs[r][c] + beta * C[gr * N + gc];
  }
#else
  // No matrix unit on this architecture. The driver never launches this kernel
  // in that case; the empty body exists only so the file compiles for older
  // targets.
  (void)M; (void)N; (void)K; (void)alpha; (void)A; (void)B; (void)beta;
  (void)C;
#endif
}

#endif  // SIMT_KERNELS_WMMA_CUH
