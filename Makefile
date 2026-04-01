# compile & run
VCS_CMD     = vcs -R -sverilog tb.sv -debug_access+all -full64 +define+FSDB
VCS_SYN_CMD = vcs -R -sverilog tb.sv -debug_access+all +neg_tchk -negdelay -full64 +define+FSDB+syn -l sim.log

# FSDB
FSDB_FILE = ccl.fsdb

LINT_SCRIPT = superlint.tcl

all: rtl

# RTL simulation
rtl:
	$(VCS_CMD)

# Post-synthesis simulation
syn:
	$(VCS_SYN_CMD)

# Design Compiler synthesis
synthesize:
	dc_shell -no_home_init -f synthesis.tcl

# open FSDB
nWave:
	nWave -ssf $(FSDB_FILE) &

# superlint
superlint:
	jg -superlint $(LINT_SCRIPT) &
  

# clean
clean:
	rm -rf *.log \
	       *.fsdb \
	       *.vpd \
	       csrc \
	       simv* \
	       daidir \
	       ucli.key \
	       jgproject \
	       build

.PHONY: all rtl syn synthesize nWave superlint clean