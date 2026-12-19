#!/usr/bin/env bash
#------------------------------------------------------------------------------
# Build the UART UVM testbench with Verilator (tested: 5.054) -> <MDIR>/vuart
#
#   scripts/build_uvm.sh [MDIR] [DEFINE ...]
#     MDIR     output directory            (default: build/obj_uvm)
#     DEFINE   e.g. BUG_TX_PARITY          (RTL bug injection, see README)
#
#   Environment:  UVM_HOME   path to uvm-core/src (default third_party/uvm-core/src)
#                 JOBS       parallel C++ jobs   (default 1; UVM needs ~2 GB per job)
#                 OBJCACHE   set to "ccache" to cache object files between builds
#                 TRACE      set to 1 to build with waveform support (+WAVE at run time)
#   Requires:     verilator >= 5.040, a C++ compiler, ~4 GB RAM (add swap if the C++
#                 compile of the UVM classes gets OOM-killed), and z3 (constraint solver
#                 used by Verilator for randomize(); `pip install z3-solver`)
#------------------------------------------------------------------------------
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UVM_HOME=${UVM_HOME:-$ROOT/third_party/uvm-core/src}
if [ ! -f "$UVM_HOME/uvm_pkg.sv" ]; then
    echo "UVM not found at $UVM_HOME. Run scripts/get_uvm.sh or set UVM_HOME." >&2; exit 1
fi
command -v verilator >/dev/null || { echo "verilator not found in PATH" >&2; exit 1; }
command -v z3 >/dev/null || echo "WARNING: z3 not found - randomize() with constraints will fail at run time" >&2

MDIR=${1:-$ROOT/build/obj_uvm}
[ $# -gt 0 ] && shift
DEFS=()
for d in "$@"; do DEFS+=("+define+$d"); done

EXTRA=()
[ "${TRACE:-0}" = "1" ] && EXTRA+=(--trace)

mkdir -p "$(dirname "$MDIR")"
cd "$ROOT"
verilator --binary --timing --assert --coverage-user -j "${JOBS:-1}" \
    --output-split 2000 --output-split-cfuncs 500 \
    -CFLAGS -O0 \
    ${EXTRA[@]+"${EXTRA[@]}"} \
    -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH \
    +define+UVM_NO_DPI ${DEFS[@]+"${DEFS[@]}"} \
    --top-module tb_top --Mdir "$MDIR" \
    +incdir+"$UVM_HOME" +incdir+tb/uvm \
    "$UVM_HOME/uvm_pkg.sv" \
    rtl/uart_baud_gen.v rtl/uart_tx.v rtl/uart_rx.v rtl/uart_top.v \
    tb/uvm/uart_if.sv tb/uvm/uart_pkg.sv tb/tb_top.sv \
    -o vuart
echo "built: $MDIR/vuart"
