# UART Transceiver with a UVM Verification Environment

A full-duplex **UART** (Verilog) verified at two levels:

1. **Step 1 - plain Verilog self-checking testbench** (runs on free Icarus Verilog): the
   fastest way to understand what is being checked.
2. **Step 2 - SystemVerilog / UVM environment** (TX agent, RX agent, scoreboard, SVA,
   covergroups, constrained-random sequences, regression runner with failure triage and
   mutation testing).

> Project built during my M.Tech (VLSI) at NIT Goa as a hands-on bridge from RTL design
> to verification methodology (UVM).

| Result (Verilator 5.054, Accellera UVM 1800.2-2020) | |
|---|---|
| Regression | **20 / 20** random seeds pass (`uart_full_test`, ~108 TX + ~105 RX frames each) |
| Functional coverage | **100 %** (3 covergroups) on every seed |
| Mutation testing | **6 / 6** injected RTL bugs detected |

---

## 1. Design (`rtl/`)

| File | Description |
|---|---|
| `uart_baud_gen.v` | divides `clk` by `DIV` to give a 16x-oversampling tick |
| `uart_tx.v` | FSM `IDLE -> SYNC -> START -> DATA -> [PARITY] -> STOP`, every bit exactly 16 ticks |
| `uart_rx.v` | 2-flop synchroniser, start-bit validation at mid-bit, mid-bit sampling, parity + framing error flags |
| `uart_top.v` | TX + RX + baud generator. `DIV = round(CLK_FREQ_HZ / (16 * BAUD_RATE))` |

Frame format: `START(0) D0..D7 [PARITY] STOP(1)`, 8 data bits, LSB first, one stop bit.
Parity is static configuration: none / even (`^data`) / odd (`~^data`).

![UART frame](docs/uart_frame.png)

*Waveform from the simple testbench: byte `0x55` on `txd`, and the loopback `rx_valid` pulse
in the middle of the stop bit.*

**Receiver details worth knowing (typical interview questions)**

* The 16x oversampling tick lets the receiver find the middle of every bit and tolerate a
  sender baud-rate error of a few percent (the testbench injects +-2 %).
* A start bit is re-checked 8 ticks later. A low pulse shorter than half a bit is a glitch
  and is ignored.
* The asynchronous `rxd` input goes through a 2-flop synchroniser (metastability).
* After a framing error the receiver waits for the line to go high again, so a break
  condition (line held low) does not produce an endless stream of frames.
* No RX FIFO: the consumer must capture `rx_data` in the one-cycle `rx_valid` pulse.

Testbench configuration: 48 MHz clock, 1 Mbaud -> `DIV = 3` -> 48 clock cycles per bit
(small numbers keep simulation fast). The default parameters of `uart_top` are
50 MHz / 115200 baud (`DIV = 27`).

---

## 2. Step 1 - simple testbench (`tb/simple/tb_uart_simple.v`)

```bash
make simple            # needs only iverilog
make simple-wave       # dumps build/simple.vcd and opens GTKWave
```

| Test | What it checks |
|---|---|
| T1 | TX -> RX loopback in all three parity modes with corner + random bytes |
| T2 | bad parity -> `rx_perr`, bad stop bit -> `rx_ferr`, recovery after a framing error |
| T3 | a quarter-bit glitch on `rxd` must NOT create a frame |
| T4 | independent serial decoder on `txd`: data, parity bit, stop bit and exact frame length |

---

## 3. Step 2 - UVM environment (`tb/uvm/`)

```
tb_top
 ├─ uart_if (interface + 6 SVA assertions + 3 cover properties)
 └─ uart_test (uart_smoke_test / uart_full_test)
     └─ uart_env
         ├─ uart_tx_agent   sequencer -> driver  (bytes into the transmitter)
         │                  monitor: accepted bytes + serial frames decoded from txd
         ├─ uart_rx_agent   sequencer -> driver  (serial frames into the receiver)
         │                  monitor: rx_valid results (data, perr, ferr)
         ├─ uart_scoreboard TX path: byte in == frame out (data, parity, stop)
         │                  RX path: frame in == result out (data, flags); glitch == no result
         └─ uart_coverage   cg_tx, cg_rx, cg_res
```

| File | Content |
|---|---|
| `uart_if.sv` | interface, assertions: held-valid, busy-after-accept, idle-in-reset, 1-cycle `rx_valid`, no-X |
| `uart_items.svh` | `uart_tx_item`, `uart_rx_item` (kind, baud error, idle time), frame and result items |
| `uart_tx_agent.svh` / `uart_rx_agent.svh` | driver, monitor, agent for each direction |
| `uart_scoreboard.svh` | analysis-port based checking, end-of-test leftovers and vacuity checks |
| `uart_coverage.svh` | covergroups and crosses (data x parity mode, frame kind x baud error, ...) |
| `uart_sequences.svh` | corner bytes, constrained-random bytes, directed RX sweep, random RX frames |
| `uart_tests.svh` | smoke test, full test (three parity modes, TX and RX traffic concurrently) |

**Stimulus:** good frames, bad parity, bad stop bit, glitches, sender baud error -2..+2 %,
random idle time, random gaps before each TX byte, full-duplex (TX and RX at the same time).

**Checks:** scoreboard (data / parity / stop / error flags / ordering / lost frames), exact
bit-grid timing of every edge on `txd` (monitor), and the interface assertions.

**Coverage:** TX byte corner values x parity mode; RX frame kind x baud-error bin and
kind x parity mode; observed result flags (clean / parity error / framing error).

### Run it (Verilator flow, tested)

Requirements: Verilator >= 5.040, a C++ compiler, about 4 GB RAM, `z3` (Verilator uses it to
solve `randomize()` constraints: `pip install z3-solver`), and the UVM library.
The first UVM build takes about 4 minutes (the UVM library is large). If the C++ compiler is
killed for lack of memory, add swap space or close other programs. Installing `ccache` and
setting `OBJCACHE=ccache` makes later rebuilds (e.g. mutants) much faster.

```bash
scripts/get_uvm.sh                    # clones Accellera uvm-core into third_party/
make uvm-build                        # first build takes a few minutes
make uvm-run TEST=uart_full_test SEED=1
make regress SEEDS=20                 # multi-seed regression + failure triage
make mutants                          # mutation testing
```

Test selection and scaling: `+UVM_TESTNAME=<test>`, `+NUM=<items per sequence>`,
`+verilator+seed+<n>`. Waveforms: `TRACE=1 scripts/build_uvm.sh build/obj_trace`, then
`build/obj_trace/vuart +UVM_TESTNAME=uart_smoke_test +WAVE` writes `build/uart_uvm.vcd` (open with GTKWave).

### Other simulators (not tested by me)

The UVM code is standard SystemVerilog, so it should run unchanged on simulators with
full UVM support, for example Vivado xsim:

```bash
xvlog -sv -L uvm rtl/*.v tb/uvm/uart_if.sv tb/uvm/uart_pkg.sv tb/tb_top.sv -i tb/uvm
xelab -L uvm tb_top -s sim && xsim sim -R -testplusarg UVM_TESTNAME=uart_full_test
```

or on EDA Playground (select UVM 1.2 and a UVM-capable simulator; upload the files,
`tb_top.sv` as testbench). Expect small differences (e.g. Verilator-only `+verilator+seed`).

Sample output (`uart_full_test`, seed 1):

```
[TEST] parity mode NONE : 30 random items per sequence
[TEST] parity mode EVEN : 30 random items per sequence
[TEST] parity mode ODD  : 30 random items per sequence
[COV]  TX 100.0%  RX 100.0%  RESULT 100.0%
[SCB]  TX frames: 108 pass / 0 fail
[SCB]  RX frames: 107 pass / 0 fail  (parity errs detected 9, framing errs detected 20, glitches rejected 16)
[RESULT] TEST PASSED
UVM_ERROR :    0
```

---

## 4. Regression runner (`scripts/run_regression.py`)

Builds once, runs N seeds, writes `logs/<test>_seedN.log` and `logs/summary.csv`, prints a
table, and **groups failures by normalised first-error signature** (times, data values and
line numbers masked) so many failing seeds with one root cause appear as one line.
Non-zero exit status on any failure.

---

## 5. Mutation testing (does the testbench catch bugs?)

The RTL contains switchable bugs (`+define+BUG_...`). `make mutants` builds each variant
and requires the UVM test to **fail**.

| Define | Injected bug | Detected by |
|---|---|---|
| `BUG_TX_PARITY` | transmitter parity polarity inverted | scoreboard (`SCB_TX`: parity bit wrong) |
| `BUG_TX_STOP_SHORT` | stop bit only half as long | TX monitor (`TX_TIMING`: edge off the bit grid) |
| `BUG_RX_EARLY_SAMPLE` | receiver validates the start bit too early, so bits are sampled off-centre | scoreboard (`SCB_RX`: data mismatch with baud error) |
| `BUG_RX_NO_GLITCH_FILTER` | start bit never re-checked, so glitches create frames | scoreboard (`SCB_RX`) |
| `BUG_RX_NO_PERR` | parity error never flagged | scoreboard (`SCB_RX`: perr expected 1, got 0); functional coverage also drops to 88.9 % |
| `BUG_RX_VALID_2CYC` | `rx_valid` stretched to two cycles | **SVA** `a_rx_valid_pulse` (and scoreboard: duplicate frame) |

```
Mutation score: 6/6
```

Several different detectors fire (scoreboard, monitor timing check, assertion, coverage),
which is what a layered environment is for.

The plain-Verilog testbench (`make simple`) is also run against these defines with iverilog
(`iverilog -g2012 -DBUG_TX_PARITY ...`). While doing this I found it originally missed
`BUG_TX_STOP_SHORT` (it only sampled the middle of the stop bit), so a minimum frame-length
check was added.

---

## 6. Limitations and ideas

* Fixed frame format (8 data bits, 1 stop bit), no RX FIFO, no flow control.
* Parity configuration may only change while the DUT is idle (the tests do this between phases).
* The virtual sequencer / register-model layers of UVM are not used (not needed here).
* Ideas: RX FIFO + AXI4-Lite or APB register interface, UVM RAL model, formal proof of the
  assertions, a second agent on a loopback with injected line noise.

## Repository layout

```
rtl/                    uart_baud_gen.v  uart_tx.v  uart_rx.v  uart_top.v
tb/simple/              tb_uart_simple.v
tb/uvm/                 uart_if.sv  uart_pkg.sv  *.svh
tb/tb_top.sv            top module
scripts/                build_uvm.sh  get_uvm.sh  run_regression.py  plot_frame.py
docs/uart_frame.png     waveform
Makefile  LICENSE  README.md
```

## License

MIT, see [LICENSE](LICENSE).

## Author

**Anubhav Dutta**, M.Tech VLSI, NIT Goa ·
[GitHub](https://github.com/anubhav666) · [LinkedIn](https://linkedin.com/in/luke-anubis)
