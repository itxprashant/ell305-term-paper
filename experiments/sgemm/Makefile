# ---------------------------------------------------------------------------
# Build for the SGEMM optimisation study.
#
#   make                 build ./bench for the architecture in ARCH
#   make ARCH=70         build for Volta instead of Turing
#   make run             build and run the default size sweep
#   make quick           build and run a single small size (smoke test)
#   make ptx             emit PTX for the register-blocked kernel
#   make sass            emit disassembly, useful for checking the inner loop
#   make tables          regenerate the paper's tables from results.csv
#   make clean
#
# ARCH defaults to 75, which is the Turing generation used by the free tier of
# the notebook service this study was run on. Set it to match your device.
# ---------------------------------------------------------------------------

NVCC    ?= nvcc
ARCH    ?= 75
STD     ?= c++14

NVCCFLAGS := -O3 -std=$(STD) -arch=sm_$(ARCH) -lineinfo \
             --expt-relaxed-constexpr -Xptxas -v
LDFLAGS   := -lcublas

HEADERS := common.cuh kernels.cuh kernels_wmma.cuh machine.cuh
SIZES   ?= 1024,2048,4096
ITERS   ?= 20

.PHONY: all run quick ptx sass tables clean

all: bench

bench: bench.cu $(HEADERS)
	$(NVCC) $(NVCCFLAGS) -o $@ bench.cu $(LDFLAGS)

run: bench
	./bench --sizes $(SIZES) --iters $(ITERS) --csv results.csv \
	        --machine machine.csv

# Smoke test: one small size, few repetitions, naive versions included so that
# every kernel in the ladder is at least verified once.
quick: bench
	./bench --sizes 1024 --iters 5 --warmup 2 --csv results_quick.csv \
	        --machine machine_quick.csv

ptx: bench.cu $(HEADERS)
	$(NVCC) $(NVCCFLAGS) -ptx -o sgemm.ptx bench.cu

sass: bench
	cuobjdump -sass bench > bench.sass
	@echo "wrote bench.sass"

tables:
	python3 make_tables.py --csv results.csv --machine machine.csv \
	        --outdir ../../paper/tables

clean:
	rm -f bench sgemm.ptx bench.sass
