# Writing conventions for "The SIMT Bargain"

Six authors and several drafting sessions produce one document, so the rules
below are binding. They exist to make independently written chapters read as a
single paper and to keep the LaTeX compiling.

## Build

```bash
cd paper
latexmk -pdf main.tex     # or: make
make stats                # pages, words, floats, bib entries
make tables               # regenerate measured tables from experiments/sgemm
```

### Layout decisions already made

- **One-sided.** The course specifies a 0.5 inch *left* gutter. A two-sided
  layout alternates the binding margin between recto and verso, so `oneside`
  is the setting that actually complies, and it avoids blank versos.
- **Float lists are two-column and short-form.** With over 200 floats and
  full-sentence captions, the unabridged lists ran to twenty pages. Every
  `\caption` therefore carries a short optional argument, and the List of
  Figures and List of Tables are set in two columns.
- **Short captions are generated, not written.** Run
  `python3 tools/shorten_captions.py chapters/*.tex` after adding or editing
  captions. It derives each short form from the caption's first sentence,
  keeps `\cref` (which survives being written to the `.lof`), drops citations
  and labels, and is safe to re-run. Do not hand-edit a `\caption[...]`
  argument: the next run will regenerate it.
- **`siunitx` is loaded.** Use `\num{4096}` and `\SI{256}{\mebi\byte}` rather
  than typing digit groups and units by hand.
- **Sentence-initial reference macros.** `\Bca{12.6.1}` renders "Section
  12.6.1" for use at the start of a sentence; `\bca{12.6.1}` renders
  "\S12.6.1" for use mid-sentence.
- **Table widths.** The text block is about 146 mm. A table with more than
  three prose columns needs explicit `p{}` widths with
  `>{\raggedright\arraybackslash}`, or it will overflow. Check `make` output:
  the target is no overfull box above about 15 pt.

`make stats` is the budget instrument. The course asks for roughly 150 pages
**or** 35,000 words; at 11 pt single-spaced on A4 those two targets are only
simultaneously satisfiable if the document is about 60% non-prose. If page
count is short, add a figure, a worked numeric example, or a table. Do not add
prose.

## Global targets

| Quantity | Target | Current |
| --- | --- | --- |
| Body pages, chapters 1-11 | ~150 | 145 |
| Total pages including apparatus | ~180 | 181 |
| Words in text | 35,000-40,000 | 40,317 |
| Figures | ~110, all TikZ/pgfplots | 110 |
| Tables | ~80, booktabs | 83 |
| Listings | ~35, CUDA or PTX | 38 |
| Bibliography | primary sources only | 76 entries, 75 cited |

The body is on target; the excess over 150 total pages is front matter (13
pages), appendices (17) and bibliography (5). Before adding material, check
`make stats`; before removing any, prefer cutting a weak float to cutting a
derivation.

Per-chapter page budgets are in the plan and repeated at the top of each
chapter file as a comment.

## Voice and spelling

- Third person plural for authorial acts: "we derive", "we measured".
- **British spelling**: optimisation, behaviour, modelling, normalise,
  analyse, labelled, centre. (Exception: quoted vendor terminology keeps its
  own spelling, e.g. "Tensor Memory Accelerator".)
- Present tense for architecture, past tense for our own measurements.
- No marketing register. "Hopper's fourth-generation Tensor Cores deliver
  unprecedented throughput" is not a sentence in this paper. State the
  mechanism, then the number, then the citation.
- Every quantitative claim is either derived in place, measured by us and
  labelled as such, or cited.

## Structure of a chapter file

```latex
% ---------------------------------------------------------------------------
% Chapter N -- short title           budget: NN pages
% ---------------------------------------------------------------------------
\chapter{Title}
\label{ch:slug}

\textbookmap{Primary: \bcaapp{B}, \bca{B.3}. Secondary: \bca{12.4.8}.}

<one or two paragraphs stating what this chapter argues>

\section{...}
```

The `\textbookmap{}` line is mandatory. Appendix A is assembled from these
declarations, and the course form (Q8) asks for exactly this mapping.

## Label registry

Chapter labels are fixed; never invent a new one for an existing chapter.

| Label | Chapter |
| --- | --- |
| `ch:second-processor` | 1 Why a second kind of processor exists |
| `ch:graphics-pipeline` | 2 The graphics pipeline and its ancestry |
| `ch:simt-vs-simd` | 3 Flynn, vectors, and where SIMT differs |
| `ch:sm` | 4 The streaming multiprocessor |
| `ch:divergence` | 5 Control divergence |
| `ch:memory` | 6 The GPU memory hierarchy |
| `ch:cuda` | 7 The programming model: CUDA |
| `ch:sgemm` | 8 A measured optimisation study |
| `ch:tensor-cores` | 9 Tensor cores |
| `ch:multigpu` | 10 Multi-GPU, NVLink, scaling out |
| `ch:conclusion` | 11 Conclusion |
| `app:textbook-map` | A Prescribed-text coverage map |
| `app:listings` | B Complete kernel listings |
| `app:repro` | C Reproducibility |

Float labels are namespaced by chapter number to prevent collisions:

- figures `fig:chN-slug`
- tables `tab:chN-slug`
- listings `lst:chN-slug`
- equations `eq:chN-slug`
- sections `sec:chN-slug`

Cross-chapter references use `\cref` only: `\cref{ch:memory}`,
`\cref{fig:ch6-coalescing}`.

## Figures

- TikZ or pgfplots only. No `\includegraphics` of a raster image anywhere.
- Use the shared styles from `preamble.tex`; do not redefine colours locally.
  Structural blocks: `blk`, `memblk`, `alublk`, `ctrlblk`, `netblk`, `okblk`,
  `badblk`, `idleblk`. Grid cells: `cell`, `activecell`, `inactivecell`,
  `hotcell`, `warmcell`, `memcell`. Arrows: `flow`, `dataflow`, `ctrlflow`,
  `timeaxis`. Text: `note`, `lbl`, `hdr`. Axes: `simtaxis`, `simtbar`.
- Semantic colour discipline: blue is memory, orange is arithmetic, purple is
  control, teal is interconnect, green is the efficient case, red is the
  pathological case, grey is idle.
- Captions are full sentences and say what the reader should conclude, not
  just what is drawn. A caption that reads "SM block diagram" is a defect;
  "Each Volta processing block owns its scheduler and register-file partition,
  so a stalled warp in one quadrant cannot idle the other three" is correct.
- Keep pictures under `\linewidth`. Scale with `scale=` plus
  `transform shape`, or set explicit coordinates in centimetres.
- Prefer several small precise diagrams over one crowded one.

## Tables

`booktabs` rules only (`\toprule`, `\midrule`, `\bottomrule`); never `\hline`
or vertical rules. Long tables use `longtable` with repeated headers.

## Listings

Use the `simtcode` style already set by `\lstset`. Chapter-body listings show
the 15-25 line heart of a kernel; the complete compilable file goes in
Appendix B. Every listing has a caption and a `lst:chN-*` label.

## Numbers

Three categories, never blurred:

1. **Derived** here from stated assumptions. Show the arithmetic.
2. **Measured** by us. Say "measured", name the GPU, and cite
   `\cref{app:repro}` for the protocol. Numbers come from
   `experiments/sgemm/results.csv` via `tables/`. Never hand-type a GFLOP/s
   value into a chapter.
3. **Quoted** from a vendor whitepaper or a microbenchmark paper. Cite at the
   point of use.

Undocumented microarchitecture (cache line sizes, register banking,
instruction latencies) is always attributed to the microbenchmark study that
measured it: `\citep{jia2018volta}`, `\citep{jia2019turing}`,
`\citep{wong2010demystifying}`, `\citep{mei2017memoryhierarchy}`,
`\citep{abdelkhalik2022ampere}`, `\citep{luo2024hopperbench}`. Present such
claims as properties of a measured chip, not as architectural guarantees.

## Citation keys in frequent use

`sarangi2022bca`, `hennessy2017quantitative`, `kirk2016pmpp`,
`lindholm2008tesla`, `nickolls2010gpuera`, `nickolls2008scalable`,
`volkov2008benchmarking`, `volkov2016thesis`, `williams2009roofline`,
`jouppi2017tpu`, `markidis2018tensorcore`, `choquette2018volta`,
`choquette2021a100`, `choquette2023hopper`, `flynn1966`, `flynn1972`,
`amdahl1967`, `gustafson1988`, `hill2008amdahl`, `dennard1974`,
`esmaeilzadeh2011dark`, `russell1978cray`, `montrym2005geforce6800`,
`lindholm2001vertexengine`, `blythe2006d3d10`, `buck2004brook`,
`owens2007gpgpusurvey`, `dally2021gpuevolution`, `keckler2011gpufuture`,
`fung2007dwf`, `eltantawy2016mimd`, `eltantawy2014multipath`,
`diamos2011threadfrontiers`, `meng2010warpsubdivision`, `bakhoda2009gpgpusim`,
`hong2009analytical`, `lai2013sgemm`, `lee2010debunking`,
`foley2017nvlink`, `li2020nvlink`, `narayanan2021efficient`,
`shoeybi2019megatron`, `micikevicius2018mixed`, `micikevicius2022fp8`,
`kalamkar2019bfloat16`, `ieee754-2019`, `sun2023dissectingtensorcore`,
`raihan2019tensorcoremodel`, `yang2020hierarchicalroofline`,
`nvidia_cuda_guide`, `nvidia_best_practices`, `nvidia_ptx`, `nvidia_cublas`,
`nvidia_cutlass`, `nvidia_nsight_compute`, `nvidia_nccl`,
`nvidia_volta_whitepaper`, `nvidia_turing_whitepaper`,
`nvidia_ampere_whitepaper`, `nvidia_hopper_whitepaper`,
`nvidia_fermi_whitepaper`, `nvidia_kepler_whitepaper`, `intel_sdm`, `arm_sve`,
`patterson1985risc`, `kogge1981pipelined`, `tullsen1995smt`,
`smith1982decoupled`, `moore1965`.

Do not cite a key that is not in `refs.bib`; add the entry first.

## Macros to use rather than retyping

`\simt`, `\simd`, `\sm`, `\smem`, `\code{}`, `\kernel{}`, `\gflops`,
`\tflops`, `\gbs`, `\tbs`, `\flopbyte`, `\matA`, `\matB`, `\matC`, `\matD`,
`\ai`, `\peakflops`, `\peakbw`, `\ridge`, `\bcabook`, `\bca{}`, `\bcaapp{}`,
`\hpsix`, `\textbookmap{}`, and the `keypoint` environment for a boxed
statement of a chapter's central claim.

## Checking a chapter in isolation

Concurrent `latexmk` runs in `paper/` collide. To test one chapter without
disturbing the main build, compile a wrapper in a scratch directory:

```latex
% /tmp/chk/test.tex
\documentclass[11pt,a4paper]{report}
\input{/abs/path/to/paper/preamble}
\begin{document}
\input{/abs/path/to/paper/chapters/06-memory-hierarchy}
\bibliography{/abs/path/to/paper/refs}
\end{document}
```

```bash
cd /tmp/chk && pdflatex -interaction=nonstopmode -file-line-error test.tex
```

Fix every `! ` error before considering the chapter done. `Reference ...
undefined` and `Citation ... undefined` warnings are expected in isolation,
because the wrapper has no other chapters.
