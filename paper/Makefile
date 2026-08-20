# ---------------------------------------------------------------------------
# Build and audit targets for "The SIMT Bargain".
#
#   make            build main.pdf
#   make stats      page count, word count, figure/table/listing counts
#   make tables     regenerate LaTeX tables from experiment CSV output
#   make clean      remove build intermediates
#   make distclean  also remove main.pdf
# ---------------------------------------------------------------------------

MAIN    := main
TEXS    := $(wildcard *.tex) $(wildcard chapters/*.tex) $(wildcard tables/*.tex)
RESULTS := ../experiments/sgemm/results.csv
GENTAB  := ../experiments/sgemm/make_tables.py

.PHONY: all stats tables clean distclean watch

all: $(MAIN).pdf

$(MAIN).pdf: $(TEXS) refs.bib
	latexmk -pdf $(MAIN).tex

watch:
	latexmk -pdf -pvc $(MAIN).tex

# Regenerate the measured-results tables and plot data from the CSV that the
# benchmark harness writes. Safe to run without a CSV: the script emits
# placeholder tables that state the measurement is pending.
tables:
	python3 $(GENTAB) --csv $(RESULTS) --outdir tables

# The course sets a joint target of roughly 150 pages / 35,000 words, which
# only works if the document is figure-dense. This target reports both numbers
# plus the float counts, so drift is visible after every chapter.
stats: $(MAIN).pdf
	@echo "=============================================="
	@echo " Pages   : $$(pdfinfo $(MAIN).pdf | awk '/^Pages/ {print $$2}')"
	@echo " Words   : $$(texcount -inc -total -q -sum $(MAIN).tex 2>/dev/null | awk '/^Words in text/ {print $$4}')"
	@echo " Figures : $$(grep -c '\\begin{figure}' chapters/*.tex | awk -F: '{s+=$$2} END {print s}')"
	@echo " Tables  : $$(grep -c '\\begin{table}\|\\begin{longtable}' chapters/*.tex | awk -F: '{s+=$$2} END {print s}')"
	@echo " Listings: $$(grep -c '\\begin{lstlisting}' chapters/*.tex | awk -F: '{s+=$$2} END {print s}')"
	@echo " Cites   : $$(grep -o '@[a-zA-Z]*{' refs.bib | wc -l) bib entries"
	@echo "=============================================="

clean:
	latexmk -c
	rm -f chapters/*.aux

distclean:
	latexmk -C
	rm -f chapters/*.aux
