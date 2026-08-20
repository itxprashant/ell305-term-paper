# Measured SGEMM optimisation study

Experimental apparatus for Chapter 8 of the ELL305 term paper *The SIMT
Bargain*. One kernel, single-precision general matrix multiply, carried through
ten successive optimisations, with the arithmetic intensity of each derived
analytically and its position on a **measured** Roofline reported.

```
C  <-  alpha * A * B  +  beta * C          A: M x K, B: K x N, C: M x N
```

All matrices are square, row-major, and their dimension is a multiple of every
tile size used. `alpha = 1` and `beta = 0`, which makes each kernel idempotent
so that repeated timing runs do not accumulate into `C`; the load of `C` is
still issued, so the traffic model that counts it stays accurate.

## The ladder

| v | Optimisation | The one thing that changes |
| --- | --- | --- |
| 1 | naive, uncoalesced | baseline; lane index runs down a column of `B` |
| 2 | coalesced index map | same arithmetic, transposed thread-to-output mapping |
| 3 | shared-memory tiled | 32x32 tile staged on chip, reuse factor 32 |
| 4 | transposed and padded | `A` tile held transposed, row pitch padded by one word |
| 5 | register blocked | 128x128x8 block tile, 8x8 accumulators per thread |
| 6 | vectorised | 128-bit global and shared-memory accesses |
| 7 | double buffered | next K-tile prefetched into registers during compute |
| 8 | tuned geometry | best of a sweep over four tile shapes |
| 9 | tensor core | binary16 multiplicands, binary32 accumulate |
| 10 | vendor library | cuBLAS SGEMM, as the roof a real library reaches |

Version 9 does **not** compute the same function as versions 1 to 8: its
multiplicands are rounded to binary16. It is verified against the
single-precision reference under a deliberately looser tolerance, and the paper
says so wherever its number appears.

Three extra rows are recorded as labelled **diagnostics**, not as steps of the
ladder, because each isolates a single effect:

| id | Variant | What it isolates |
| --- | --- | --- |
| 41 | v4 with the padding removed | the cost of a 32-way bank conflict |
| 81-84 | the four swept tile shapes | the shape of the tile-geometry optimum |
| 101 | cuBLAS `GemmEx` with half inputs | the vendor's tensor-core roof |

## Files

| File | Contents |
| --- | --- |
| `common.cuh` | error checking, device query, timing protocol, cost model, CSV writer |
| `kernels.cuh` | versions 1 to 8 |
| `kernels_wmma.cuh` | version 9, plus the float-to-half conversion kernel |
| `machine.cuh` | microbenchmarks for the two Roofline ceilings |
| `bench.cu` | driver: runs, verifies and records everything |
| `make_tables.py` | turns the CSV into the paper's LaTeX tables and pgfplots figures |
| `run_colab.ipynb` | end-to-end notebook for a hosted GPU session |
| `Makefile` | build, run, PTX and disassembly targets |

## Running it

Locally, with a CUDA toolkit and a device of compute capability 7.0 or later:

```bash
make ARCH=75          # 70 Volta, 75 Turing, 80 Ampere, 89 Ada
make quick            # smoke test: one size, every version verified
make run              # full sweep -> results.csv, machine.csv
make tables           # regenerate paper/tables/*.tex from the CSVs
```

Without a local GPU, open `run_colab.ipynb` in a hosted notebook session with a
GPU runtime and execute the cells in order. It detects the compute capability,
builds, verifies, measures, and writes the same two CSV files.

## Measurement protocol

The numbers are only worth reporting if the protocol is stated, so it is fixed
in code rather than left to the operator:

- **Warm-up.** Three untimed runs per kernel are discarded, so the measurement
  does not pay for just-in-time compilation, first-touch faults, or a clock
  ramping up from idle.
- **Per-run events.** Every timed run is bracketed by its own CUDA event pair,
  so the whole distribution is available rather than only a mean.
- **Median, not minimum.** The reported time is the median of the timed runs.
  The minimum flatters a kernel by reporting whichever run caught the highest
  boost clock. The minimum and maximum are recorded too, so the spread is
  visible in the CSV.
- **Verification before timing is believed.** Every version is compared against
  the vendor library result over the whole matrix, and both the maximum
  absolute error and the relative Frobenius error are recorded. A row that
  failed verification is still written, marked `verified=0`, so it cannot be
  silently mistaken for a valid result.
- **Measured ceilings.** Both Roofline roofs are microbenchmarked on the same
  device in the same session: a streaming triad over arrays far larger than the
  last-level cache for bandwidth, and a register-resident chain of independent
  fused multiply-adds for arithmetic. Quoting a specification-sheet peak
  instead would produce a roof no kernel can reach and would make every
  measured point look worse than it is.
- **Static occupancy from the runtime.** Registers per thread, shared memory
  per block and blocks per multiprocessor come from `cudaFuncGetAttributes` and
  `cudaOccupancyMaxActiveBlocksPerMultiprocessor`. This is the theoretical
  occupancy of the launch configuration, which is what the resource argument in
  the paper predicts; it is not the achieved occupancy a profiler would report,
  and the paper does not claim otherwise.

## Traffic model

The arithmetic intensity in the results is derived, not measured. For a block
tile of `BM` by `BN` output elements and square matrices of dimension `N`, `A`
is re-read once per column block and `B` once per row block:

```
bytes  =  s_ab * ( N^2 * N/BN  +  N^2 * N/BM )  +  4 * 2 * N^2
flops  =  2 * N^3
AI     =  flops / bytes
```

where `s_ab` is the size of an element of `A` and `B`, four bytes for single
precision and two for the half-precision version. The unblocked kernels are the
`BM = BN = 1` case, which correctly reproduces their `2 N^3` element reads.

This is a *compulsory-traffic* model: it assumes no reuse other than the
blocking the kernel performs explicitly. A real cache captures some additional
reuse, so a measured point can legitimately sit slightly above the roof this
model implies. Where that happens the paper treats it as evidence about the
cache rather than as a measurement error, and says which of the two it is.

## Reading the CSV

One row per (problem size, version). Columns fall into four groups: the
platform, the identity of the version, the timing distribution, and the derived
model. The platform columns are repeated on every row on purpose, so that a
single row is self-describing when it is pasted into a report or a message.
