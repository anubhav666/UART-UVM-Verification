#!/usr/bin/env python3
"""
run_regression.py - build / regress / mutate the UART UVM verification environment
(Verilator flow).

  python3 scripts/run_regression.py --build               # build once
  python3 scripts/run_regression.py --seeds 20            # 20 seeds of uart_full_test
  python3 scripts/run_regression.py --seeds 5 --test uart_smoke_test
  python3 scripts/run_regression.py --mutants             # inject each RTL bug, expect FAIL
  python3 scripts/run_regression.py --simple              # Icarus plain-Verilog testbench

Outputs: logs/<test>_seed<N>.log, logs/summary.csv, a table, and a failure-triage
view that groups failures by normalised first error message.
Exit status is non-zero if any run fails (or any mutant survives).
"""
import argparse, csv, os, re, subprocess, sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOGS = ROOT / "logs"
BUILD = ROOT / "build"
MAIN_DIR = BUILD / "obj_uvm"
MUTANTS = ["BUG_TX_PARITY", "BUG_TX_STOP_SHORT", "BUG_RX_EARLY_SAMPLE",
           "BUG_RX_NO_GLITCH_FILTER", "BUG_RX_NO_PERR", "BUG_RX_VALID_2CYC"]


def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def build(mdir: Path, defines=()):
    mdir.parent.mkdir(exist_ok=True)
    for attempt in (1, 2):                       # one retry: C++ compile can be OOM-killed on small machines
        r = sh([str(ROOT / "scripts" / "build_uvm.sh"), str(mdir), *defines], cwd=ROOT)
        if r.returncode == 0 and (mdir / "vuart").exists():
            return
    sys.exit(f"build failed ({' '.join(defines) or 'clean'}):\n{r.stdout[-1500:]}\n{r.stderr[-1500:]}")


def normalise(line: str) -> str:
    line = re.sub(r"@ \d+", "@ *", line)
    line = re.sub(r"0x[0-9a-fA-F]{2}", "0x**", line)
    line = re.sub(r"\(\d+\)", "(*)", line)
    line = re.sub(r"\d+%", "*%", line)
    return line.strip()[:160]


def run_one(binary: Path, test: str, seed: int, num, tag: str):
    LOGS.mkdir(exist_ok=True)
    cmd = [str(binary), f"+UVM_TESTNAME={test}", f"+verilator+seed+{seed}"]
    if num:
        cmd.append(f"+NUM={num}")
    r = sh(cmd, cwd=ROOT, timeout=900)
    out = r.stdout + r.stderr
    (LOGS / f"{tag}_seed{seed}.log").write_text(out)

    passed = ("TEST PASSED" in out and r.returncode == 0
              and re.search(r"UVM_ERROR :\s+0\b", out) and re.search(r"UVM_FATAL :\s+0\b", out))
    cov = re.search(r"COVERAGE: ([\d.]+)%", out)
    tx = re.search(r"TX frames: (\d+) pass / (\d+) fail", out)
    rx = re.search(r"RX frames: (\d+) pass / (\d+) fail", out)
    sva = "Assertion failed" in out
    first = next((l for l in out.splitlines() if "UVM_ERROR" in l and "@" in l and "[" in l), "")
    if not first and sva:
        first = next(l for l in out.splitlines() if "Assertion failed" in l)
    detector = ("SVA" if sva else
                re.search(r"\[(SCB_TX|SCB_RX|TX_TIMING)\]", first).group(1)
                if re.search(r"\[(SCB_TX|SCB_RX|TX_TIMING)\]", first) else "-")
    return {
        "test": test, "seed": seed, "result": "PASS" if passed else "FAIL",
        "coverage": float(cov.group(1)) if cov else -1.0,
        "tx_pass": int(tx.group(1)) if tx else 0, "rx_pass": int(rx.group(1)) if rx else 0,
        "detector": detector, "first_error": first,
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--build", action="store_true", help="(re)build the clean UVM testbench")
    ap.add_argument("--seeds", type=int, default=10, help="number of seeds (1..N)")
    ap.add_argument("--test", default="uart_full_test")
    ap.add_argument("--num", type=int, help="items per sequence (+NUM)")
    ap.add_argument("--mutants", action="store_true", help="mutation testing")
    ap.add_argument("--simple", action="store_true", help="run the plain-Verilog Icarus testbench")
    a = ap.parse_args()

    if a.simple:
        BUILD.mkdir(exist_ok=True)
        c = sh(["iverilog", "-g2012", "-o", str(BUILD / "simple.vvp"),
                *map(str, sorted((ROOT / "rtl").glob("*.v"))), str(ROOT / "tb/simple/tb_uart_simple.v")])
        if c.returncode:
            sys.exit(c.stderr)
        out = sh(["vvp", str(BUILD / "simple.vvp")]).stdout
        print(out)
        sys.exit(0 if "TEST PASSED" in out else 1)

    if a.mutants:
        print("Mutation testing: every injected RTL bug must make the UVM test FAIL\n")
        if not (MAIN_DIR / "vuart").exists() or a.build:
            build(MAIN_DIR)
        survived = []
        for m in MUTANTS:
            mdir = BUILD / f"obj_{m}"
            print(f"  building {m} ...", flush=True)
            build(mdir, [m])
            r = run_one(mdir / "vuart", a.test, 1, a.num, m)
            killed = r["result"] == "FAIL"
            print(f"  {m:<26} {'KILLED  ' if killed else 'SURVIVED'} by {r['detector']:<10} {normalise(r['first_error'])[:90]}")
            if not killed:
                survived.append(m)
        print(f"\nMutation score: {len(MUTANTS) - len(survived)}/{len(MUTANTS)}")
        sys.exit(1 if survived else 0)

    if a.build or not (MAIN_DIR / "vuart").exists():
        print("building UVM testbench (first build takes a few minutes) ...", flush=True)
        build(MAIN_DIR)

    rows = []
    for s in range(1, a.seeds + 1):
        rows.append(run_one(MAIN_DIR / "vuart", a.test, s, a.num, a.test))
        r = rows[-1]
        print(f"  seed {s:>3}  {r['result']}  cov={r['coverage']:5.1f}%  tx={r['tx_pass']:>4}  rx={r['rx_pass']:>4}", flush=True)

    LOGS.mkdir(exist_ok=True)
    with open(LOGS / "summary.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=rows[0].keys()); w.writeheader(); w.writerows(rows)

    n_pass = sum(r["result"] == "PASS" for r in rows)
    print(f"\n{n_pass}/{len(rows)} passed; average functional coverage "
          f"{sum(r['coverage'] for r in rows) / len(rows):.1f}%")
    buckets = defaultdict(list)
    for r in rows:
        if r["result"] == "FAIL":
            buckets[normalise(r["first_error"]) or "no error line (hang / crash?)"].append(r["seed"])
    if buckets:
        print("\nFailure triage (first error signature -> seeds)")
        for sig, seeds in sorted(buckets.items(), key=lambda kv: -len(kv[1])):
            print(f"  [{len(seeds):>3}] {sig}\n        seeds: {seeds}")
    sys.exit(0 if n_pass == len(rows) else 1)


if __name__ == "__main__":
    main()
