# ELL305 Term Paper — Candidate Topics

Working notes for choosing a term paper topic for **ELL305 Computer Architecture (UG)**,
IIT Delhi, taught by Sumantra Dutta Roy (SDR) and Subrat Kar (SK).

---

## 1. What the deliverable actually is

From the course form and the [course page](https://www.cse.iitd.ac.in/~sumantra/courses/arch_ug/arch_ug.html):

| Item | Requirement |
| --- | --- |
| Length | ~150 pages / ~35,000 words, A4, 1" margins, 0.5" gutter, 11 pt, single-spaced |
| Format | LaTeX (recommended), AsciiDoc, or Typst |
| Figures | TikZ / CircuiTikZ / a text2diagram language (kroki.io, text-to-diagram.com) |
| Bibliography | Zotero → BibTeX |
| Submissions | v0.1, v0.2, v0.3 (6 marks each, on GitHub + Gradescope), v1.0 (12 marks) by **11 Nov 2026** |
| Form asks | Q7: tentative title. Q8: which chapters/sections of the prescribed text your paper spans |

Prescribed text: **S. R. Sarangi, _Basic Computer Architecture_, v3.07** ([PDF](https://srsarangi.github.io/archbook/archbook.pdf)).
Its chapter structure, which every idea below is mapped against:

```
1  Introduction to Computer Architecture       8  Computer Arithmetic
   Part I — Architecture: Software Interface   9  Processor Design
2  The Language of Bits                       10  Principles of Pipelining
3  Assembly Language (SimpleRisc)                 Part III — Organization: System Design
4  ARM Assembly Language                      11  The Memory System
5  x86 Assembly Language                      12  Multiprocessor Systems
6  RISC-V Assembly Language                   13  I/O and Storage Devices
   Part II — Organization: Processor Design       Part IV — Appendix
7  Logic Gates, Registers, and Memories        A  Case Studies of Real Processors
                                               B  Graphics Processors
```

Secondary texts named on the course page, worth citing because the instructor chose them:
Hennessy & Patterson *A Quantitative Approach* 6e (HP6), **P. Kogge, _The Architecture of
Pipelined Computers_, 1977**, and **Patterson, "Reduced Instruction Set Computers", CACM 1985**.

### The density constraint nobody notices

35,000 words over 150 pages is **~233 words per page**. A normal 11 pt single-spaced A4 page
holds ~600 words. So the target document is roughly **60% non-prose**: figures, tables,
listings, equations, timing diagrams.

Budget for **150–250 TikZ figures and tables**. This should drive topic choice more than
anything else: *pick a topic that is naturally diagrammatic and naturally tabular.* A topic
where you would have to pad with prose is the wrong topic. A topic where every subsection
wants a circuit, a pipeline space–time diagram, a state machine, or a measured plot is the
right one.

---

## 2. Top three recommendations

If you want the short version:

1. **Idea A — "The Cost of a Carry"** if you want the safest high-scoring paper. Pure
   CircuiTikZ, unbounded figure supply, directly extends SDR's own lectures on gate delay,
   static hazards, and the O(√n) / O(log n) adder derivations he did in class.
2. **Idea D — "What Does 'Faster' Mean?"** if you want the most intellectually distinctive
   paper. It is the one topic in the syllabus that is genuinely argumentative rather than
   expository, and you can generate original measurements on your own laptop.
3. **Idea H — "ISA Wars, Re-litigated"** if you want maximum alignment with the instructor's
   stated interests. He assigns Patterson's CACM'85 paper, lectured on RISC history, on
   microprogramming, and on the 1995 Pentium story. This paper is a direct continuation of
   his lectures with 40 years of hindsight.

Everything else is developed below, roughly in syllabus order.

---

## 3. Idea catalogue

Each entry: the pitch, why it can carry 150 pages, the textbook mapping for form Q8, a
chapter skeleton with page budget, the figure supply, anchor references, and the risk.

---

### Idea A — *The Cost of a Carry: A Unified Delay–Area–Power Study of Binary Adder Architectures*

**Pitch.** Addition is the one operation the whole machine is built on, and there are a dozen
ways to do it, each a different point on the delay–area trade-off curve. Take the problem
from a single half adder to modern parallel-prefix networks, and treat "how fast can you add"
as a question with a rigorous answer rather than a list of circuits.

**Why it carries 150 pages.** Every adder family is a circuit diagram plus a delay
derivation plus a critical-path table. There are ~10 families (ripple-carry, carry-select,
carry-skip, carry-lookahead, Kogge–Stone, Brent–Kung, Ladner–Fischer, Han–Carlson, Sklansky,
carry-save, conditional-sum), each with a general-n construction, a worked 16-bit and 64-bit
instance, and a fan-in-constrained variant. Then the same treatment extends to multipliers
(Booth, Wallace tree) and dividers (restoring, non-restoring, SRT, Goldschmidt,
Newton–Raphson). You can also *build* them: write the adders in Verilog, synthesize with
Yosys against an open cell library, and report real gate counts and critical paths — which
turns the whole paper into measurement rather than recitation.

**Textbook mapping (Q8).**
- **Primary:** Ch. 8 *Computer Arithmetic* — 8.1 (all of Addition: 8.1.1–8.1.5), 8.2
  (Multiplication: 8.2.2 Iterative, 8.2.3 Booth, 8.2.4 the O(log²n) algorithm, 8.2.5 Wallace
  tree), 8.3 (Division: restoring, non-restoring), 8.4–8.6 (floating-point add/multiply/divide,
  Goldschmidt, Newton–Raphson).
- **Strong secondary:** Ch. 7 §7.1 (CMOS transistors, NAND/NOR construction), §7.2
  (combinational logic, multiplexers — the carry-select building block), §7.3.8 (metastability),
  as the delay model's foundation.
- **Supporting:** Ch. 2 §2.2–2.4 (binary representation, 2's complement, IEEE 754) for the
  number-system preliminaries; Ch. 9 §9.2.4 and §9.5.4 (the ALU inside the processor) and
  Ch. 10 §10.10 (dynamic vs leakage power, the ED² metric) to close the loop on why adder
  choice matters at the system level.

**Skeleton (page budget).**
1. Preliminaries: transistors, gates, and what a "gate delay" honestly means (12) — pick up
   SDR's own "clear as mud" point about propagation delay depending on implementation
2. Static and dynamic hazards; why they matter and the one case where they are useful (10)
3. Ripple-carry: the O(n) baseline, area optimality (8)
4. Carry-select and carry-skip: Bedrij's construction, the O(√n) derivation, optimal block sizing (16)
5. Carry-lookahead: generate/propagate algebra, the fan-in wall, the two-phase O(log n) design (20)
6. Parallel prefix as a unifying theory: Kogge–Stone, Brent–Kung, Sklansky, Han–Carlson as
   points in one design space; the depth–size–fanout trilemma (25)
7. Multiplication: partial products, Booth recoding, carry-save arrays, Wallace/Dadda trees (22)
8. Division: why it is the hard one; restoring, non-restoring, SRT, and the Pentium FDIV bug
   as a case study in what a bad lookup table costs (18)
9. Floating point: alignment, rounding hardware, fused multiply-add (14)
10. Synthesis results: measured area/delay/power across the whole family (12)
11. Modern reduced-precision arithmetic: bfloat16, FP8, integer MACs in ML accelerators (10)

**Figure supply.** Essentially unlimited, and all CircuiTikZ: gate schematics, carry chains,
prefix graphs (these are beautiful in TikZ), Booth recoding tables, Wallace tree reduction
diagrams, critical-path highlight overlays, area-vs-delay Pareto scatter plots from synthesis.

**Anchors.** Kogge & Stone, *A Parallel Algorithm for the Efficient Solution of a General
Class of Recurrence Equations*, IEEE ToC 1973 · Brent & Kung, *A Regular Layout for Parallel
Adders*, IEEE ToC 1982 · Ladner & Fischer, *Parallel Prefix Computation*, JACM 1980 ·
Han & Carlson, ARITH-8 1987 · Bedrij, *Carry-Select Adder*, IRE Trans. 1962 · Wallace,
*A Suggestion for a Fast Multiplier*, 1964 · Weste & Harris, *CMOS VLSI Design* Ch. 11 ·
Ercegovac & Lang, *Digital Arithmetic* · Intel, *Statistical Analysis of Floating Point Flaw*, 1994.

**Risk.** Low. The failure mode is being a well-drawn textbook chapter rather than a paper.
Mitigate with the synthesis experiments and a genuine argument in Ch. 6 that parallel prefix
subsumes the classical families.

---

### Idea B — *From Adder to Accelerator: A Bottom-Up Reconstruction of a RISC-V Core*

**Pitch.** Build a working RV32I processor from NAND gates upward, documenting every design
decision, and then pipeline it, add caches, and measure it. The paper *is* the design
document, with the reasoning that a textbook omits.

**Why it carries 150 pages.** This is the entire Part II of the book done for real, with
RISC-V instead of SimpleRisc, and every choice defended. Datapath diagrams, control-signal
tables (huge), microcode listings, pipeline space–time diagrams, forwarding-condition
matrices, hazard case enumerations, waveform captures. Verilator + a RISC-V toolchain make
every claim checkable, and running riscv-tests gives you a correctness section.

**Textbook mapping (Q8).** This is the widest-span option — Part II end to end.
- **Primary:** Ch. 9 *Processor Design* (all of it: 9.2 units, 9.3 hardwired control unit,
  9.4–9.8 microprogrammed data path, microassembly, horizontal vs vertical microprogramming)
  and Ch. 10 *Principles of Pipelining* §10.1–10.7 (pipeline design, hazards, software
  solutions, interlocks, forwarding), §10.8 (precise exceptions), §10.9 (performance).
- **Strong secondary:** Ch. 7 (gates, flip-flops, registers, SRAM — the primitives you build
  from), Ch. 8 §8.1–8.3 (the ALU you drop in), Ch. 6 *RISC-V Assembly Language* (§6.1–6.5,
  the ISA you implement, including instruction encoding).
- **Supporting:** Ch. 11 §11.2 (adding an I- and D-cache), Ch. 3 §3.3.14 (contrast with
  SimpleRisc encoding), Appendix A (comparison against Cortex-M3, a real small core).

**Skeleton.** Preliminaries and methodology (10) · RV32I as a specification: what the ISA
actually demands of hardware (14) · primitives: gates, flip-flops, register file, SRAM
macros (14) · the ALU (12) · single-cycle datapath and its control (18) · hardwired vs
microprogrammed control, with both implemented and compared (20) · the 5-stage pipeline (20) ·
hazards: detection, interlocks, forwarding, the complete condition table (22) · exceptions
and interrupts done precisely (12) · caches and the memory interface (14) · verification and
measured results: CPI, Fmax, area, riscv-tests, CoreMark (14).

**Figure supply.** Very high and all structural. Datapaths, control ROM layouts, pipeline
diagrams, waveforms exported to TikZ, bubble/forwarding illustrations.

**Anchors.** Waterman & Asanović, *The RISC-V Instruction Set Manual* Vol. I/II · Patterson &
Hennessy, *Computer Organization and Design, RISC-V Edition* · Harris & Harris, *Digital
Design and Computer Architecture, RISC-V Edition* · Wilkes, *The Best Way to Design an
Automatic Calculating Machine*, 1951 (the microprogramming origin) · Smith & Pleszkun,
*Implementing Precise Interrupts in Pipelined Processors*, IEEE ToC 1988 · SiFive E31 and
Rocket Chip documentation.

**Risk.** Medium-high on *time*, not difficulty. If the RTL slips, the paper slips. Mitigate
by getting a single-cycle core passing riscv-tests before v0.2 and treating pipelining as the
v0.3 milestone. Also: the highest overlap with what other students will attempt.

---

### Idea C — *Speculation and Its Discontents: Branch Prediction from the Delayed Branch to TAGE, and the Security Bill That Came Due*

**Pitch.** Trace one idea — guessing the future to keep a pipeline full — from the 2-cycle
delay slot SDR showed in class to TAGE and perceptron predictors, then argue that Spectre was
not a bug but the natural invoice for forty years of unchecked speculation.

**Why it carries 150 pages.** Every predictor is a diagram plus a state machine plus an
accuracy table, and there are many: static heuristics, BTB, bimodal, two-level adaptive
(GAg/GAp/PAg/PAs), gshare, tournament, YAGS, perceptron, TAGE, TAGE-SC-L, ITTAGE. You can
*measure* all of them: the Championship Branch Prediction (CBP) traces are public, and a
simulator for the whole family is a few hundred lines. That gives you an original accuracy
study across ~15 predictors × ~20 traces, which is a mountain of legitimate tables and plots.
Then the security half — Spectre v1/v2, Meltdown, branch target injection, retpolines, IBRS,
and the microcode updates that delivered the fixes — closes an argument rather than a survey.

**Textbook mapping (Q8).**
- **Primary:** Ch. 10 §10.4.3 (control hazards), §10.5.2 (software solutions to control
  hazards — the delayed branch), §10.6.3 (the branch-lock condition), §10.11.1 (Branch
  Prediction), §10.11.4 (out-of-order pipelines, where speculation becomes load-bearing),
  §10.9 (the performance equation — quantifying the cost of a misprediction).
- **Strong secondary:** Ch. 11 §11.2 (cache structure — the covert channel that makes
  Spectre observable), §11.3.1 (the AMAT model, used to price a Flush+Reload), §11.4 (virtual
  memory and privilege — what Meltdown broke).
- **Supporting:** Ch. 3 §3.3.9 and Ch. 6 §6.3.1 (conditional branch semantics), Ch. 9 §9.4
  (microprogramming — the mechanism by which the mitigations were actually shipped),
  Ch. 12 §12.4.8 (SMT, and why sibling threads share predictors), Appendix A (branch
  prediction in Cortex-A15 and Sandy Bridge).

**Skeleton.** Why branches hurt: quantifying control hazards (12) · the software era: delay
slots, optimized delayed branches, compiler heuristics, and why the delay slot died (14) ·
static prediction and the BTB (10) · bimodal and the 2-bit saturating counter (10) ·
two-level adaptive prediction: the Yeh–Patt taxonomy in full (20) · combining predictors:
gshare, tournament, hybrid (14) · perceptron and neural prediction (12) · TAGE and geometric
history length (16) · an original evaluation across the family on CBP traces (20) ·
speculation as an attack surface: Spectre, Meltdown, and friends (22) · mitigations and their
measured cost (14).

**Figure supply.** Predictor block diagrams, FSM diagrams, history register tables,
misprediction-rate plots, pipeline squash space–time diagrams, Flush+Reload timing histograms
(you can produce a real one on your own laptop).

**Anchors.** Smith, *A Study of Branch Prediction Strategies*, ISCA 1981 · Yeh & Patt,
*Two-Level Adaptive Training Branch Prediction*, MICRO 1991 · McFarling, *Combining Branch
Predictors*, DEC WRL TN-36, 1993 · Jiménez & Lin, *Dynamic Branch Prediction with
Perceptrons*, HPCA 2001 · Seznec & Michaud, *A Case for (Partially) TAgged GEometric History
Length Branch Prediction*, JILP 2006 · Kocher et al., *Spectre Attacks*, IEEE S&P 2019 ·
Lipp et al., *Meltdown*, USENIX Security 2018 · Kogge 1977 (for the pre-history).

**Risk.** Low-medium. Simulator effort is modest. Keep the security half from swallowing the
architecture half — the paper is about speculation, not about exploits.

---

### Idea D — *What Does "Faster" Mean? A Critical History of Computer Performance Measurement*

**Pitch.** The first topic on the syllabus is "performance measurement", and it is the one
where the field has repeatedly and publicly fooled itself. Take it seriously: the performance
equation, why MIPS and MFLOPS are meaningless, the 1986–1988 CACM fight over arithmetic vs
harmonic vs geometric means, Amdahl vs Gustafson, the entire evolution of SPEC CPU,
benchmarketing, the reproducibility crisis in architecture measurement, Roofline, and the
power/energy metrics that replaced raw speed.

**Why it carries 150 pages.** Because it is genuinely argumentative and every argument has a
numerical example. You can also do *original experiments cheaply on your own machine*: show
that changing an environment variable's length changes measured runtime (the Mytkowicz
result), that link order changes SPEC scores, that turbo and thermal state destroy
repeatability, that geometric-mean summarization reorders machine rankings on real data. That
is an original contributions section requiring nothing but a laptop and discipline. It also
lets you build a large appendix of measurement methodology tables.

**Textbook mapping (Q8).**
- **Primary:** Ch. 10 §10.9 *Performance Metrics* in full — §10.9.1 the performance
  equation, §10.9.2–10.9.3 ideal and non-ideal pipeline performance, §10.9.4 performance of a
  *suite* of programs (the summarization problem), §10.9.5 the compiler–architecture–technology
  interrelationship; and §10.10 *Power and Temperature Issues* (§10.10.2 dynamic power,
  §10.10.3 leakage, §10.10.4 temperature modelling, §10.10.5 the ED² metric).
- **Strong secondary:** Ch. 12 §12.1 (Moore's law and its implications), §12.2.3 (Amdahl's
  Law) — extended to Gustafson, and to Hill & Marty's multicore reformulation.
- **Supporting:** Ch. 11 §11.3.1 (the AMAT model as a performance model), Ch. 1 §1.5 (ISA
  design goals, since "generic — capture the common case" is a performance claim), Ch. 8 and
  Ch. 13 §13.8 (arithmetic and storage benchmarks as domain-specific instances),
  Appendix A/B (published performance claims for real CPUs and GPUs, read critically).

**Skeleton.** The question and why it is hard (10) · latency, throughput, and the performance
equation (14) · the single-number fallacies: MIPS, MFLOPS, clock rate, and the "megahertz
myth" (14) · summarizing a suite: the arithmetic/harmonic/geometric mean controversy,
worked with real SPEC data (18) · benchmark design: from Whetstone and Dhrystone to SPEC CPU
2017, and how each generation was gamed (22) · parallel scaling: Amdahl, Gustafson,
Karp–Flatt, Hill & Marty, and the limits of speedup (18) · power, energy, and thermal metrics:
why ED² and not watts (16) · measurement bias and the reproducibility problem, with original
experiments (20) · modelling instead of measuring: Roofline, CPI stacks, top-down analysis (14) ·
the modern landscape: MLPerf, TOP500 vs HPCG, and what "faster" means for accelerators (12).

**Figure supply.** Plots, and lots of them: speedup curves, Roofline diagrams (very
TikZ-friendly), CPI stacks, mean-summarization comparisons on the same data, measurement-bias
histograms, historical SPEC-score timelines, power-vs-performance Pareto fronts.

**Anchors.** Amdahl, AFIPS 1967 · Gustafson, *Reevaluating Amdahl's Law*, CACM 1988 ·
Fleming & Wallace, *How Not to Lie with Statistics*, CACM 1986 · J. E. Smith, *Characterizing
Computer Performance with a Single Number*, CACM 1988 · Hill & Marty, *Amdahl's Law in the
Multicore Era*, IEEE Computer 2008 · Mytkowicz et al., *Producing Wrong Data Without Doing
Anything Obviously Wrong!*, ASPLOS 2009 · Curtsinger & Berger, *STABILIZER*, ASPLOS 2013 ·
Hoefler & Belli, *Scientific Benchmarking of Parallel Computing Systems*, SC 2015 · Williams,
Waterman & Patterson, *Roofline*, CACM 2009 · Yasin, *A Top-Down Method for Performance
Analysis*, ISPASS 2014 · HP6 Ch. 1.

**Risk.** Low technically, medium on *positioning*: it is the least "hardware" of the options,
so you must keep it anchored in architecture (pipelines, caches, power) rather than drifting
into statistics. Its compensating strength is that it is the most original-sounding title in
the room and the only one where you can plausibly produce new data with no special equipment.

---

### Idea E — *Living With the Memory Wall: A Quantitative Anatomy of the Memory Hierarchy*

**Pitch.** Wulf and McKee predicted in 1995 that memory latency would eventually dominate
everything. It did. Take one real machine, measure its entire hierarchy from L1 to swap, and
use the measurements to structure a full treatment of why each level exists and what it costs.

**Why it carries 150 pages.** The hierarchy has many levels and each one is a design space:
cache organization (associativity, block size, indexing, replacement, write policy),
prefetching (stride, stream, GHB, temporal), the TLB and page-table walk, DRAM internals
(banks, rows, refresh, scheduling policies, DDR5 vs HBM vs LPDDR), NUMA, and the storage tier.
The measurement angle is the differentiator: pointer-chasing microbenchmarks recover the whole
hierarchy's latency/associativity/line-size structure empirically, and each recovered parameter
is a plot. Cachegrind/perf give miss-rate breakdowns per benchmark.

**Textbook mapping (Q8).**
- **Primary:** Ch. 11 *The Memory System* in full — §11.1 (locality, characterizing temporal
  and spatial locality), §11.2 (cache lookup and design, read/write, insert/replace/evict),
  §11.3 (the mathematical model, the 3C's, hit-time and miss-penalty reduction), §11.4
  (virtual memory, paging, swap space, MMU, advanced paging features).
- **Strong secondary:** Ch. 7 §7.4 (SRAM, CAM, DRAM, ROM — the physical substrate of each
  level), Ch. 12 §12.4.4–12.4.6 (physical view of memory, shared caches, coherent private
  caches, NUMA), §12.4.3 (consistency, insofar as it constrains the memory system).
- **Supporting:** Ch. 10 §10.9 (performance equation, to price a miss) and §10.10 (memory
  power), Ch. 13 §13.8.4 (flash — the bottom of the hierarchy, and NVM blurring the line),
  Appendix A (real cache hierarchies in Cortex-A15, Bobcat, Sandy Bridge).

**Skeleton.** The memory wall, quantified on real silicon (12) · locality: definitions,
measurement, and what programs actually do (16) · SRAM, DRAM, and flash as physical devices (14) ·
basic cache design and the full lookup path (20) · the design space: associativity, block size,
replacement policies from LRU to RRIP, write policies (22) · multi-level hierarchies,
inclusion policies, and the AMAT calculus (14) · prefetching (16) · virtual memory, TLBs, page
walks, and huge pages (20) · DRAM internals and the memory controller (16) · original
measurement study: recovering one machine's entire hierarchy empirically (18).

**Figure supply.** Very high. Cache structure diagrams, address-decomposition diagrams, state
machines, latency-vs-stride plots (the classic hierarchy staircase), DRAM bank timing
diagrams, page-table walk diagrams (4-level x86-64 is a great figure), miss-rate curves.

**Anchors.** Wulf & McKee, *Hitting the Memory Wall*, CAN 1995 · Hill & Smith, *Evaluating
Associativity in CPU Caches*, IEEE ToC 1989 · Denning, *The Working Set Model*, CACM 1968 ·
Jouppi, *Improving Direct-Mapped Cache Performance by the Addition of a Small
Fully-Associative Cache and Prefetch Buffers*, ISCA 1990 · Jaleel et al., *RRIP*, ISCA 2010 ·
Rixner et al., *Memory Access Scheduling*, ISCA 2000 · Jacob, Ng & Wang, *Memory Systems:
Cache, DRAM, Disk* · Drepper, *What Every Programmer Should Know About Memory*, 2007 · HP6
Appendix B (explicitly assigned in this course).

**Risk.** Medium. This is the most "already written" topic — the risk is producing a
compressed HP6 Appendix B. The original measurement study is what saves it; commit to it
from v0.1, not as an afterthought.

---

### Idea F — *Agreeing on What Happened: Cache Coherence and Memory Consistency from MSI to the C++ Memory Model*

**Pitch.** Two cores, one memory, no shared clock. Coherence and consistency are the two
different problems this creates, they are constantly confused, and the resolution runs from
snooping protocols in hardware all the way up to `std::atomic` in your source code. SDR spent
three of his own lectures on write-invalidate — this is the full story.

**Why it carries 150 pages.** Protocols are state machines, and state machines are figures.
MSI, MESI, MOESI, MESIF, Dragon, Firefly, directory protocols (full-map, limited-pointer,
sparse), plus the transient states real protocols need (the stable-state diagrams in textbooks
are a lie, and saying so with the full transient-state tables is a genuine contribution at
this level). Consistency gives you SC, TSO, PSO, RMO, release consistency, ARMv8, RISC-V
RVWMO, and the C++11/Java models — each with litmus tests. And litmus tests are *runnable*:
`herd7`/`litmus7` let you both formally model and empirically execute them on real ARM and x86
machines, giving original data.

**Textbook mapping (Q8).**
- **Primary:** Ch. 12 *Multiprocessor Systems* — §12.4.2 (Coherence), §12.4.3 (Memory
  Consistency), §12.4.5–12.4.6 (shared caches, coherent private caches), §12.4.7 (implementing
  a consistency model), §12.2.1–12.2.2 (coupling, shared memory vs message passing), §12.4.8
  (multithreaded processors), §12.6 (interconnection networks — the fabric coherence runs on).
- **Strong secondary:** Ch. 11 §11.2 (cache structure, since coherence is defined over cache
  lines) and §11.2.3–11.2.6 (write policies, eviction — which coherence must interact with).
- **Supporting:** Ch. 10 §10.8 (interrupts/atomicity), Ch. 5 §5.3.4 and Ch. 6 §6.2 (atomic
  and fence instructions in x86 / RISC-V), Ch. 12 §12.2.3 (Amdahl — why any of this is worth
  the trouble), HP6 Ch. 5 §5.1–5.2 (assigned by the course).

**Skeleton.** Why parallel hardware, and what breaks (12) · coherence defined precisely, and
why "cores see the same value" is not a definition (12) · snooping: MSI, MESI, MOESI, with
full transition tables (24) · update vs invalidate: Dragon and Firefly (12) · scaling past a
bus: directory protocols (20) · what real protocols look like: transient states, races, and
verification (16) · consistency is a different problem: SC and why it is expensive (14) ·
relaxed models: TSO, PSO, RMO, release consistency (20) · real ISAs: x86-TSO, ARMv8, RVWMO,
with litmus tests run on real hardware (18) · the language level: C++11/Java, data races, and
the compiler's role (14).

**Figure supply.** Protocol state diagrams (excellent in TikZ), message sequence charts,
litmus-test execution diagrams with happens-before edges, directory layouts, topology
diagrams.

**Anchors.** Sorin, Hill & Wood, *A Primer on Memory Consistency and Cache Coherence*, 2nd ed.
(the single best source) · Lamport, *How to Make a Multiprocessor Computer That Correctly
Executes Multiprocess Programs*, IEEE ToC 1979 · Adve & Gharachorloo, *Shared Memory
Consistency Models: A Tutorial*, IEEE Computer 1996 · Sewell et al., *x86-TSO*, CACM 2010 ·
Alglave, Maranget & Tautschnig, *Herding Cats*, TOPLAS 2014 · Boehm & Adve, *Foundations of
the C++ Concurrency Memory Model*, PLDI 2008 · Censier & Feautrier, *A New Solution to
Coherence Problems in Multicache Systems*, IEEE ToC 1978.

**Risk.** Medium. Consistency is conceptually the hardest thing in the syllabus and it is easy
to write confidently wrong things about it. The saving grace is that `herd7` will tell you when
you are wrong. Budget real time for the formal-models chapter.

---

### Idea G — *A Machine Wakes Up: The Complete Path from Power-On Reset to the First User Instruction*

**Pitch.** SDR spent four lectures on "how does a computer boot up?" — nobody writes this down
properly at an undergraduate level. Follow a single x86-64 machine from the moment power is
stable to the moment `/sbin/init` executes, naming every piece of hardware, every address, and
every mode transition along the way.

**Why it carries 150 pages.** Because the boot path traverses *the entire syllabus in order*:
reset vector and ROM (Ch. 7), microcode load (Ch. 9), real mode → protected → long mode and
the construction of page tables (Ch. 11), DRAM training and the memory controller (Ch. 11),
PCIe enumeration and BAR assignment (Ch. 13), interrupt controller setup (Ch. 10, 13), AP
startup via IPIs (Ch. 12), storage and the bootloader (Ch. 13). It is a *narrative spine* that
justifies covering everything, which is exactly what a 150-page survey needs — and it is a
genuinely unusual angle that no other student will pick.

**Textbook mapping (Q8).**
- **Primary:** Ch. 13 *I/O and Storage Devices* — §13.1 (I/O system design and layering),
  §13.5 (I/O port vs memory-mapped addressing), §13.6 (polling, interrupts, DMA), §13.7
  (PCI Express, SATA, USB), §13.8 (hard disks, flash — where the bootloader lives); and
  Ch. 11 §11.4 (virtual memory, paging, MMU — built during boot).
- **Strong secondary:** Ch. 9 §9.4–9.8 (microprogramming and microcode — firmware/microcode
  update is a boot-time step), Ch. 7 §7.4.3–7.4.4 (DRAM and ROM), Ch. 10 §10.8
  (interrupts/exceptions, the IDT and vectoring).
- **Supporting:** Ch. 1 §1.2 (structure of a desktop), §1.7 (von Neumann vs Harvard — the
  boot path makes the distinction concrete), Ch. 5 §5.2 (x86 machine model, segmentation,
  addressing modes), Ch. 12 §12.4.4 (bringing up secondary cores).

**Skeleton.** What "off" means: power sequencing, reset, and the state of a CPU at
instruction zero (14) · the reset vector and the SPI flash (12) · microcode: what actually
executes first, and firmware update as a mechanism (16) · UEFI/BIOS architecture: PEI, DXE,
BDS (18) · DRAM training and memory-controller initialization (14) · building an address
space: real → protected → long mode, GDT, page tables (20) · device discovery: PCIe
enumeration, BAR assignment, IOMMU setup (18) · interrupts: PIC → APIC → MSI-X (14) · storage
and handoff: partition tables, bootloaders, the kernel entry point (14) · bringing up the
other cores (10).

**Figure supply.** Memory maps (great tables), address-space transition diagrams, PCIe
topology trees, timing/sequence diagrams, register-layout tables (CR0/CR3/CR4, GDT entries,
BAR formats) — the register-layout figures alone are dozens of pages of legitimate content.

**Anchors.** UEFI Specification 2.10 · Intel SDM Vol. 3A Ch. 9 (Processor Management and
Initialization) · Yao & Zimmer, *Building Secure Firmware* · coreboot documentation · PCI
Express Base Specification · Arm Trusted Firmware documentation · Kogge 1977 and Wilkes 1951
for the microcode lineage.

**Risk.** Medium. The references are specifications and industry documentation rather than
peer-reviewed papers, which slightly weakens the "Zotero bibliography" story — compensate by
pairing each mechanism with an academic paper (e.g. IOMMU papers for DMA protection, secure
boot papers for the trust chain). Also verify with SDR that a systems-level topic counts as
"architecture" for his purposes.

---

### Idea H — *ISA Wars, Re-litigated: Forty Years After "Reduced Instruction Set Computers"*

**Pitch.** Patterson's CACM'85 paper is on this course's reading list. Its central claims have
been tested by four decades of silicon, an x86 that internally became a RISC, an ARM that
conquered mobile and then the datacenter, and a RISC-V that made the argument again from
scratch. Re-run the argument with modern evidence and ask what actually turned out to matter.

**Why it carries 150 pages.** Comparative ISA analysis is inherently tabular: instruction
formats, addressing modes, encoding densities, register counts, condition-code models,
calling conventions — for SimpleRisc, ARM, x86-64, and RISC-V side by side, which the textbook
conveniently gives you four full chapters of raw material for. Then instruction-encoding
diagrams for each. Then a measured code-density and dynamic-instruction-count study: compile
the same benchmark suite for ARM64, x86-64, RV64GC and RV64G, and report static size, dynamic
instruction counts, and instruction-mix histograms. That is a real experimental contribution
requiring only cross-compilers and QEMU.

**Textbook mapping (Q8).** This is the widest span across Part I.
- **Primary:** Ch. 1 §1.4–1.7 (the language of instructions, the four ISA design goals,
  completeness, Turing-machine arguments, Harvard vs von Neumann) and the four ISA chapters:
  Ch. 3 (SimpleRisc, esp. §3.3.14 encoding), Ch. 4 (ARM, esp. §4.2.8 conditional execution and
  §4.4 encoding), Ch. 5 (x86, esp. §5.1.2 features, §5.2.4 addressing modes, §5.5 encoding),
  Ch. 6 (RISC-V, esp. §6.1.1 base ISAs and extensions, §6.5 encoding).
- **Strong secondary:** Ch. 9 §9.3–9.8 (hardwired vs microprogrammed control — the decode
  cost that the whole debate is about), Ch. 10 §10.9 (the performance equation, which is
  literally the framework in which "RISC wins" was argued: instruction count × CPI × cycle time).
- **Supporting:** Ch. 2 §2.5 (strings, for x86's string instructions), Ch. 12 §12.5.2–12.5.3
  (SIMD extensions — where CISC-style complexity came back), Appendix A (Cortex-A8/A15 vs
  Atom/Sandy Bridge as the empirical test cases), HP6 Ch. 1 and Appendix A.

**Skeleton.** What an ISA is and what it is for (12) · the four design goals, and the
theoretical minimum (completeness, single-instruction ISAs) (14) · the CISC rationale in its
own terms: the semantic gap, microcode, memory cost (16) · the RISC argument as originally
made (16) · four ISAs dissected side by side (26) · instruction encoding as an engineering
problem: density, decodability, extensibility, compressed instructions (20) · what happened
inside x86: μop translation, macro-op fusion, μop caches — the RISC core with a CISC wrapper (18) ·
an original code-density and instruction-mix study across four ISAs (18) · what actually
mattered: the Blem et al. result that ISA is largely performance-neutral, and what that implies (14) ·
the RISC-V thesis: modularity, extensions, and open standardization (14).

**Figure supply.** Encoding bit-field diagrams (dozens), instruction-format tables, decoder
pipeline diagrams, code-size bar charts, instruction-mix histograms, ISA feature matrices.

**Anchors.** Patterson & Ditzel, *The Case for the Reduced Instruction Set Computer*, CAN 1980 ·
Patterson, *Reduced Instruction Set Computers*, CACM 1985 (assigned) · Colwell et al.,
*Instruction Sets and Beyond*, IEEE Computer 1985 (the counter-argument) · Blem, Menon &
Sankaralingam, *Power Struggles: Revisiting the RISC vs. CISC Debate*, HPCA 2013 ·
Waterman, *Design of the RISC-V Compressed Instruction Set Extension*, UCB TR 2016 ·
Hennessy & Patterson, *A New Golden Age for Computer Architecture*, CACM 2019 (Turing lecture) ·
Wilkes 1951 · Kogge 1977.

**Risk.** Low. Best alignment with the instructor's own framing. Main danger is writing an
opinion piece; keep it anchored to the measured study and to the encoding analysis.

---

### Idea I — *Numbers That Machines Believe: Representation, Rounding, and the Precision Retreat*

**Pitch.** Start with why two's complement won, go through IEEE 754 in full rigour, and end
with the modern reversal: after fifty years of chasing more precision, machine learning has
driven hardware back down to 16, 8, and 4 bits. Argue about what is being traded away.

**Why it carries 150 pages.** Number formats are tables and bit-field diagrams, and there are
many: sign-magnitude, 1's complement, biased, 2's complement, fixed point, FP32/FP64/FP16,
bfloat16, TF32, FP8 (E4M3/E5M2), FP4, MX formats, posits, logarithmic number systems. Each
gets a format diagram, a dynamic-range/precision analysis, and an error study you can *run* in
numpy. Then the hardware: adders, multipliers, FMA units, and Kulisch accumulators. Then the
case studies: Pentium FDIV, Ariane 5, the Patriot missile clock drift, and catastrophic
cancellation in real code. Then the ML precision retreat with measured accuracy-vs-bit-width
curves you can generate yourself.

**Textbook mapping (Q8).**
- **Primary:** Ch. 2 *The Language of Bits* — §2.2 (positive integers, sizes), §2.3 (all four
  negative-integer schemes), §2.4 (fixed point, generic floating point, IEEE 754, denormals,
  double precision, floating-point mathematics); and Ch. 8 §8.4 (FP addition, rounding and its
  implementation, opposite signs, the generic algorithm), §8.5 (FP multiplication), §8.6 (FP
  division: simple, Goldschmidt, Newton–Raphson).
- **Strong secondary:** Ch. 8 §8.1–8.3 (the integer adders/multipliers/dividers the FP units
  are built from), Ch. 7 §7.2 (combinational blocks: shifters, muxes for alignment/normalization).
- **Supporting:** Ch. 12 §12.5 (SIMD/vector — where low precision pays off most), Appendix B
  (GPU compute and tensor cores), Ch. 6 §6.4 (RISC-V floating-point instructions and rounding
  modes), Ch. 5 §5.4 (x87 and SSE floating point, including x87's 80-bit oddity).

**Skeleton.** Representation as a design problem (10) · integers: four ways to do negatives,
and why one won (16) · fixed point and its uses (10) · IEEE 754 in full: normals, denormals,
infinities, NaNs, rounding modes (24) · the arithmetic of error: ulps, catastrophic
cancellation, non-associativity, and reproducibility (18) · FP hardware: alignment,
normalization, sticky bits, FMA (20) · division and transcendentals: Goldschmidt, Newton–Raphson,
CORDIC, table methods (16) · when it goes wrong: FDIV, Ariane 5, Patriot (12) · the precision
retreat: FP16, bfloat16, FP8, MX, integer quantization, with measured accuracy curves (20) ·
alternatives: posits, LNS, stochastic rounding, and whether IEEE 754 should be replaced (14).

**Figure supply.** Bit-field format diagrams (many), number-line density plots (very
TikZ-friendly), error-distribution histograms, FP adder datapath schematics, rounding-decision
tables, quantization accuracy curves.

**Anchors.** IEEE 754-2019 · Goldberg, *What Every Computer Scientist Should Know About
Floating-Point Arithmetic*, ACM CSUR 1991 · Kahan's writings on 754 · Muller et al., *Handbook
of Floating-Point Arithmetic* · Gustafson & Yonemoto, *Beating Floating Point at Its Own Game:
Posit Arithmetic*, 2017 · Wang et al., *Training Deep Neural Networks with 8-bit Floating Point
Numbers*, NeurIPS 2018 · Micikevicius et al., *Mixed Precision Training*, ICLR 2018 · Intel
FDIV white paper, 1994 · Ercegovac & Lang.

**Risk.** Low-medium. Slight risk of being read as "numerical analysis, not architecture" —
counter by keeping the hardware chapters (FP datapaths, FMA, tensor-core MAC units)
substantial rather than decorative.

---

### Idea J — *The SIMT Bargain: How the GPU Became a General-Purpose Multiprocessor*

**Pitch.** GPUs solved parallelism by giving something up: independent control flow per lane.
Explain the bargain precisely — warps, divergence, coalescing, latency hiding through massive
multithreading — and trace it from the fixed-function graphics pipeline to tensor cores.

**Why it carries 150 pages.** Architecture diagrams at several levels (SM, warp scheduler,
register file, shared memory banks, memory hierarchy), the CUDA execution model, and — the key
asset — a *measurable* performance study. Take one kernel (SGEMM or a stencil), optimize it
through 8–10 successive versions (naive → coalesced → tiled → register-blocked → double-buffered →
tensor-core), and report the speedup and Roofline position of each. That is a well-defined,
highly quantitative, figure-dense contribution, and Colab gives you a GPU for free.

**Textbook mapping (Q8).**
- **Primary:** Appendix B *Graphics Processors* in full (B.1 graphics pipeline and the fusion
  with HPC, B.2 the Tesla architecture, B.3 streaming multiprocessors, B.4 computation on a
  GPU, B.5 CUDA); and Ch. 12 §12.5 *SIMD Multiprocessors* (§12.5.1 vector processors, §12.5.2
  software interface, §12.5.3 SSE, §12.5.4 predicated instructions, §12.5.5 vector processor
  design).
- **Strong secondary:** Ch. 12 §12.2.2 (shared memory vs message passing), §12.2.3 (Amdahl),
  §12.3 (design space / Flynn's taxonomy), §12.4.8 (multithreading — the latency-hiding
  mechanism SIMT depends on), §12.6 (interconnection networks, on-chip and NVLink).
- **Supporting:** Ch. 11 §11.1–11.2 (locality and caches — coalescing is a spatial-locality
  argument; shared memory is a software-managed cache), Ch. 8 (the arithmetic in a tensor
  core), Ch. 10 §10.9–10.10 (performance and power metrics, perf/watt).

**Skeleton.** Why a second kind of processor exists (12) · the graphics pipeline and its
fixed-function ancestry (14) · Flynn's taxonomy, SIMD, vectors, and where SIMT differs (16) ·
the SM: warps, schedulers, the register file, and occupancy (20) · control divergence: the
cost of the bargain, reconvergence stacks, independent thread scheduling (16) · the GPU memory
hierarchy: coalescing, shared memory banking, L2, HBM (20) · the programming model: CUDA,
blocks, grids, synchronization (16) · a measured optimization study of one kernel (20) ·
tensor cores and the domain-specific turn (14) · multi-GPU, NVLink, and scaling out (12).

**Figure supply.** High. SM block diagrams, warp-divergence timelines, memory-coalescing
access-pattern diagrams (excellent TikZ), bank-conflict diagrams, Roofline plots, speedup
waterfalls across kernel versions.

**Anchors.** Lindholm et al., *NVIDIA Tesla: A Unified Graphics and Computing Architecture*,
IEEE Micro 2008 · Nickolls & Dally, *The GPU Computing Era*, IEEE Micro 2010 · Volkov &
Demmel, *Benchmarking GPUs to Tune Dense Linear Algebra*, SC 2008 · Jia et al., *Dissecting
the NVIDIA Volta GPU Architecture via Microbenchmarking*, 2018 · Jouppi et al., *In-Datacenter
Performance Analysis of a Tensor Processing Unit*, ISCA 2017 · NVIDIA CUDA C++ Programming
Guide · HP6 Ch. 4.

**Risk.** Medium. GPU internals are under-documented and vendor-specific, so much of the
literature is microbenchmark archaeology. Also needs GPU access — confirm this before
committing.

---

### Idea K — *Ten Thousand Machines, One Computer: Architecture at Warehouse Scale*

**Pitch.** The syllabus ends at "clusters" and the textbook barely goes there. Treat the
datacenter as the unit of architecture: what changes when the machine is a building, failures
are continuous rather than exceptional, and the binding constraint is power delivery and
cooling rather than transistors.

**Why it carries 150 pages.** It is the one topic where you get to redefine every quantity in
the course at a new scale: latency (tail latency, the "latency amplification" problem),
reliability (failure rates, replication, erasure coding), interconnect (fat trees, Clos,
dragonfly, torus), and cost (TCO, PUE, capex/opex). Plenty of published measurement data from
Google, Meta, and Microsoft to build tables from, plus Amdahl-at-scale analysis you can do
yourself.

**Textbook mapping (Q8).**
- **Primary:** Ch. 12 *Multiprocessor Systems* — §12.1 (Moore's law and its implications),
  §12.2 (software for multiprocessors: loosely coupled multiprocessing, message passing,
  Amdahl's Law), §12.3 (design space), §12.6 (interconnection networks: bisection bandwidth,
  network diameter, topologies) — §12.6 becomes a central chapter rather than a closing one.
- **Strong secondary:** Ch. 13 §13.8.2 (RAID — the ancestor of datacenter-scale redundancy),
  §13.7 (I/O protocols, extended to RDMA/NVMe-oF), Ch. 11 §11.3 (the hierarchy, extended with
  network-attached tiers and the "latency numbers every programmer should know" table).
- **Supporting:** Ch. 10 §10.9–10.10 (performance and power; PUE and energy proportionality
  are the datacenter versions of §10.10), Ch. 12 §12.4.2–12.4.3 (coherence/consistency,
  contrasted with distributed consistency and CAP).

**Skeleton.** The datacenter as a computer (12) · what breaks at scale: failure as a steady
state (16) · programming models: MPI, MapReduce, and beyond (18) · scaling laws revisited:
Amdahl, Gustafson, and strong vs weak scaling with real data (16) · interconnection network
topologies and their trade-offs (22) · tail latency and the tail-at-scale problem (16) ·
storage at scale: replication vs erasure coding, RAID's descendants (16) · power, cooling,
PUE, and energy proportionality (18) · the modern ML supercluster as a case study (16).

**Figure supply.** Topology diagrams (fat tree, dragonfly, torus — all lovely in TikZ),
latency-distribution plots, scaling curves, failure-rate tables, power-flow diagrams.

**Anchors.** Barroso, Clidaras & Hölzle, *The Datacenter as a Computer* · Dean & Barroso,
*The Tail at Scale*, CACM 2013 · Barroso & Hölzle, *The Case for Energy-Proportional
Computing*, IEEE Computer 2007 · Kim et al., *Technology-Driven, Highly-Scalable Dragonfly
Topology*, ISCA 2008 · Al-Fares et al., *A Scalable, Commodity Data Center Network
Architecture*, SIGCOMM 2008 · Patterson, Gibson & Katz, *A Case for Redundant Arrays of
Inexpensive Disks*, SIGMOD 1988 · Schroeder & Gibson, *Disk Failures in the Real World*, FAST 2007.

**Risk.** Medium-high. It is the furthest from the textbook, so the Q8 mapping is the weakest
of the set, and it drifts toward distributed systems. Only pick this if you clear the scope
with the instructor first.

---

### Idea L — *The Afterlife of Microcode: Control Design from Wilkes to the Spectre Patches*

**Pitch.** SDR lectured on hardwired vs microprogrammed control, on the 1995 Pentium story,
and on microcode's "new avatar" as firmware update. Write that story properly: a 1951 idea
that was declared obsolete by RISC, quietly survived inside every x86, and turned out to be
the only mechanism by which a 2018 security catastrophe could be patched in the field.

**Why it carries 150 pages.** Control is the least-written-about part of processor design,
which is exactly why it is a good paper. Content: FSM-based hardwired control synthesis,
vertical/horizontal/diagonal microprogramming with full control-word layouts, nanocode, writable
control stores, μop translation in modern x86, μop caches, macro-op fusion, microcode update
mechanisms and their cryptographic authentication, BIST and diagnostic routines, and the
security dimension (microcode as both patch mechanism and attack surface). You can implement
both a hardwired and a microcoded control unit for the same ISA and compare them concretely.

**Textbook mapping (Q8).**
- **Primary:** Ch. 9 *Processor Design* §9.2.2 (data path and control path), §9.3 (the control
  unit), §9.4 (microprogram-based processor), §9.5 (microprogrammed data path), §9.6
  (microassembly language and the implementation of every instruction class), §9.7 (shared bus
  and control signals), §9.8 (the microcontrol unit: vertical, horizontal, and the trade-offs).
- **Strong secondary:** Ch. 7 §7.3 (sequential logic and FSMs — the hardwired alternative),
  §7.4.4–7.4.5 (ROM and PLAs — the physical control store), Ch. 10 §10.11.4 (out-of-order
  pipelines, where μops rather than instructions are the unit of work).
- **Supporting:** Ch. 5 §5.5 (x86 encoding — the decode complexity that motivates
  translation), Ch. 1 §1.5.4 ("instructions should be simple" — the claim microcode contests),
  Appendix A §A.3 (Atom and Sandy Bridge decode/μop-cache structure), Ch. 10 §10.8 (exceptions,
  which microcode must handle atomically).

**Skeleton.** What a control unit must do (12) · hardwired control: FSM synthesis, and why it
does not scale (18) · Wilkes' idea and the first microprogrammed machines (14) · vertical vs
horizontal microprogramming, with full control-word designs (22) · a complete microcoded
implementation of one ISA (20) · the RISC critique and the apparent death of microcode (14) ·
what x86 actually does: decoders, μop translation, the μop cache, macro-op fusion (22) ·
writable control stores and the microcode update mechanism (16) · microcode as a security
mechanism and a security problem (16) · a measured hardwired-vs-microcoded comparison (14).

**Figure supply.** Control-word bit-field layouts (many), FSM diagrams, control-store
organization, decoder pipeline diagrams, microcode listings, μop-cache structure.

**Anchors.** Wilkes, *The Best Way to Design an Automatic Calculating Machine*, 1951 ·
Wilkes & Stringer, *Micro-programming and the Design of the Control Circuits*, 1953 ·
Rauscher & Adams, *Microprogramming: A Tutorial and Survey*, ACM CSUR 1980 · Patterson,
*Microprogramming*, Scientific American 1983 · Chen & Patt, *Branch Prediction for Free* and
Intel P6 literature on μop translation · Koppe et al., *Reverse Engineering x86 Processor
Microcode*, USENIX Security 2017 · Intel SDM Vol. 3 Ch. 10 (microcode update facilities).

**Risk.** Medium. Narrower than the others — 150 pages requires the modern x86 and security
chapters to be substantial, and public documentation there is thin. Strong pick if you enjoy
the historical-technical register; it is also unmistakably aimed at this instructor's lectures.

---

## 4. Choosing between them

| Idea | Figure supply | Original data possible | Alignment with SDR's lectures | Textbook span | Risk |
| --- | --- | --- | --- | --- | --- |
| A — Adders | Very high | Yes (Yosys synthesis) | Very high | Ch. 7, 8 | Low |
| B — Build a core | Very high | Yes (RTL + tests) | Very high | Ch. 6–11 | Med-high |
| C — Branch prediction | High | Yes (CBP traces) | High | Ch. 10, 11 | Low-med |
| D — Performance | High (plots) | Yes (laptop only) | High | Ch. 10, 12 | Low |
| E — Memory wall | Very high | Yes (microbenchmarks) | High | Ch. 7, 11, 12 | Med |
| F — Coherence | High (FSMs) | Yes (herd7/litmus7) | Very high | Ch. 11, 12 | Med |
| G — Boot path | High (memory maps) | Partly | Very high | Ch. 1, 9, 11, 13 | Med |
| H — ISA wars | Very high | Yes (cross-compile) | Very high | Ch. 1, 3–6, 9 | Low |
| I — Number formats | High | Yes (numpy studies) | High | Ch. 2, 8 | Low-med |
| J — GPU / SIMT | High | Yes (needs a GPU) | Medium | Ch. 12, App. B | Med |
| K — Warehouse scale | Medium-high | Limited | Low | Ch. 12, 13 | Med-high |
| L — Microcode | High | Yes (two control units) | Very high | Ch. 7, 9, 10 | Med |

Three questions that should settle it:

1. **Do you want to build something or argue something?** Build → A, B, F, L. Argue → D, H, C.
2. **What hardware/tooling do you actually have?** J needs a GPU. B needs patience with RTL.
   D needs nothing but your laptop, which is a real advantage over an eight-month project.
3. **Can you name the paper's thesis in one sentence?** If not, it is a survey, and a
   150-page survey is much harder to make good than a 150-page argument. A, D, H, and L all
   have obvious theses. E and K are the ones most at risk of thesis-lessness.

---

## 5. Ready-to-paste form answers

### If you pick Idea A

> **Q7 (Title):** *The Cost of a Carry: A Unified Delay–Area–Power Study of Binary Adder,
> Multiplier, and Divider Architectures*
>
> **Q8 (Coverage):** The paper is centred on **Chapter 8 (Computer Arithmetic)** of
> S. R. Sarangi, *Basic Computer Architecture* (v3.07), which it covers in full and then
> extends. Sections 8.1.1–8.1.5 (half/full adders, ripple-carry, carry-select, carry-lookahead)
> form the core, extended to the parallel-prefix family (Kogge–Stone, Brent–Kung, Sklansky,
> Ladner–Fischer, Han–Carlson) which the book does not treat. Sections 8.2.2–8.2.5 (iterative,
> Booth, O(log²n), Wallace tree) and 8.3.2–8.3.3 (restoring and non-restoring division) are
> covered and extended with SRT division and the Pentium FDIV case study. Sections 8.4–8.6
> (floating-point addition with rounding, multiplication, and division via Goldschmidt and
> Newton–Raphson) form the final arithmetic chapter.
>
> The paper depends on **Chapter 7** for its delay model: §7.1 (CMOS transistors, NAND/NOR
> construction) and §7.2 (combinational blocks, multiplexers) supply the primitives and the
> gate-delay abstraction, and §7.4 the memory structures used for lookup-table-based methods.
> **Chapter 2** §2.2–2.4 supplies the number representations (2's complement, IEEE 754) the
> circuits operate on. The paper closes the loop with **Chapter 9** §9.2.4 and §9.5.4 (the ALU
> in the processor data path) and **Chapter 10** §10.10 (dynamic power, leakage, the ED²
> metric), which is where adder choice is finally priced.
>
> Additional non-textbook sources: Weste & Harris, *CMOS VLSI Design* (Ch. 11), Ercegovac &
> Lang, *Digital Arithmetic*, and the primary literature on parallel-prefix adders.

### If you pick Idea D

> **Q7 (Title):** *What Does "Faster" Mean? A Critical History of Computer Performance
> Measurement, from the Performance Equation to MLPerf*
>
> **Q8 (Coverage):** The paper is centred on **Chapter 10, Sections 10.9 and 10.10** of
> S. R. Sarangi, *Basic Computer Architecture* (v3.07). §10.9.1 (the performance equation)
> is the paper's organizing framework; §10.9.2–10.9.3 (ideal and non-ideal pipeline
> performance) supply the architectural mechanisms behind CPI; §10.9.4 (performance of a suite
> of programs) is expanded into a full chapter on the arithmetic/harmonic/geometric-mean
> controversy; and §10.9.5 (the compiler–architecture–technology interrelationship) motivates
> the chapter on measurement bias. §10.10.1–10.10.5 (dynamic power, leakage, temperature
> modelling, the ED² metric) form the paper's treatment of energy metrics.
>
> **Chapter 12** §12.1 (Moore's law and its implications) and §12.2.3 (Amdahl's Law) are
> covered and extended to Gustafson's law, the Karp–Flatt metric, and Hill & Marty's multicore
> reformulation. **Chapter 11** §11.3.1 (the mathematical model of the memory system) is used
> as a worked example of an analytical performance model, alongside Roofline. Supporting
> material is drawn from **Chapter 1** §1.5 (ISA design goals as implicit performance claims)
> and **Appendices A and B**, whose published performance figures for real CPUs and GPUs are
> re-read critically.
>
> Additional non-textbook sources: Hennessy & Patterson, *A Quantitative Approach* 6e (Ch. 1),
> and the primary literature on benchmark summarization (Fleming & Wallace, CACM 1986;
> J. E. Smith, CACM 1988) and measurement bias (Mytkowicz et al., ASPLOS 2009).

### If you pick Idea H

> **Q7 (Title):** *ISA Wars, Re-litigated: Forty Years After "Reduced Instruction Set
> Computers"*
>
> **Q8 (Coverage):** The paper spans the whole of **Part I (Architecture: Software Interface)**
> of S. R. Sarangi, *Basic Computer Architecture* (v3.07), and connects it to Part II.
> **Chapter 1** §1.4–1.7 provides the conceptual frame: the language of instructions, the four
> ISA design goals (§1.5.1–1.5.4), ISA completeness and the single-instruction-ISA results
> (§1.6), and the Harvard/von Neumann distinction (§1.7). The four ISA chapters are then used
> comparatively rather than sequentially: **Chapter 3** (SimpleRisc, with §3.3.14 on encoding),
> **Chapter 4** (ARM, with §4.2.8 conditional execution and §4.4 encoding), **Chapter 5** (x86,
> with §5.1.2 features, §5.2.4 addressing modes, and §5.5 encoding), and **Chapter 6** (RISC-V,
> with §6.1.1 base ISAs and extensions and §6.5 encoding). These four are dissected side by
> side on register model, addressing modes, condition codes, and encoding density.
>
> The argument is then closed on the implementation side with **Chapter 9** §9.3–9.8
> (hardwired vs microprogrammed control, and the decode cost that the RISC/CISC debate was
> fundamentally about) and **Chapter 10** §10.9.1, since the performance equation
> (instructions × CPI × cycle time) is the exact framework in which the original argument was
> conducted. **Chapter 12** §12.5.2–12.5.3 (SIMD extensions) and **Appendix A** (Cortex-A8/A15
> vs Atom/Sandy Bridge) supply the modern empirical test cases.
>
> Additional non-textbook sources: Patterson, CACM 1985 (listed on the course page);
> Patterson & Ditzel, CAN 1980; Colwell et al., IEEE Computer 1985; Blem et al., HPCA 2013.

---

## 6. Practical plan, whichever idea wins

**Repository layout.**

```
ell305-term-paper/
├── main.tex              # documentclass[11pt,a4paper], geometry with 1in margins + 0.5in gutter
├── preamble.tex          # tikz, circuitikz, pgfplots, listings, biblatex
├── chapters/             # one .tex per chapter
├── figures/              # standalone .tex per figure, compiled with the standalone class
├── bib/references.bib    # exported from Zotero (Better BibTeX, auto-export on change)
├── code/                 # simulators, RTL, benchmark scripts
├── data/                 # raw measurement output, committed
└── .github/workflows/    # CI that builds the PDF on every push
```

Notes worth acting on early:
- Use `\usepackage[a4paper,margin=1in,bindingoffset=0.5in]{geometry}` — the form specifies a
  0.5" *gutter*, which is `bindingoffset`, not extra margin.
- Compile figures as `standalone` documents and `\includegraphics` the resulting PDFs.
  Otherwise a 200-figure TikZ document takes minutes per build and you will stop building it.
- Install Zotero's Better BibTeX and turn on auto-export to `bib/references.bib`. Fix citation
  keys once, early.
- Set up the CI PDF build before writing anything. A broken build the night before v0.3 is the
  single most common way to lose easy marks.

**Version roadmap (four graded submissions, v1.0 due 11 Nov 2026).**

| Version | Target |
| --- | --- |
| v0.1 | Full outline down to subsection level, 15–20 pages of real content, complete bibliography skeleton (60+ entries), 10 finished figures, and the experimental plan stated explicitly |
| v0.2 | ~60 pages. All background/foundational chapters complete. Experimental infrastructure working end to end, even on toy inputs |
| v0.3 | ~110 pages. All technical chapters drafted. Full results collected. Only the synthesis/discussion chapters outstanding |
| v1.0 | 150 pages. Discussion and conclusions written, every figure final, bibliography clean, cross-references and index complete |

The thing that actually determines the grade is the figure pipeline. Get one figure from TikZ
source to compiled PDF to `\ref`-able float in week one, then repeat it 200 times.
