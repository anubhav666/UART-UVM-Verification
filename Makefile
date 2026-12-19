# UART verification - simple Verilog TB (Icarus) and UVM TB (Verilator)
SEEDS ?= 10
TEST  ?= uart_full_test
SEED  ?= 1

.PHONY: simple simple-wave uvm-lib uvm-build uvm-run regress mutants clean

# ---- Step 1: plain Verilog self-checking testbench (needs only iverilog) --------
simple:
	@mkdir -p build
	iverilog -g2012 -o build/simple.vvp rtl/*.v tb/simple/tb_uart_simple.v
	vvp build/simple.vvp

simple-wave:
	@mkdir -p build
	iverilog -g2012 -o build/simple.vvp rtl/*.v tb/simple/tb_uart_simple.v
	vvp build/simple.vvp +vcd
	gtkwave build/simple.vcd &

# ---- Step 2: UVM environment (Verilator >= 5.040 + z3) ---------------------------
uvm-lib:
	scripts/get_uvm.sh

uvm-build:
	scripts/build_uvm.sh

uvm-run: build/obj_uvm/vuart
	build/obj_uvm/vuart +UVM_TESTNAME=$(TEST) +verilator+seed+$(SEED)

build/obj_uvm/vuart:
	scripts/build_uvm.sh

regress:
	python3 scripts/run_regression.py --seeds $(SEEDS) --test $(TEST)

mutants:
	python3 scripts/run_regression.py --mutants

clean:
	rm -rf build logs
