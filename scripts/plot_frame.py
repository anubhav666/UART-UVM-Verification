#!/usr/bin/env python3
"""
plot_frame.py - render one UART frame from the simple-testbench VCD into a PNG
(used for docs/uart_frame.png).   make simple-wave  ->  build/simple.vcd

  python3 scripts/plot_frame.py [vcd] [out.png] [frame_index]
"""
import sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

vcd = sys.argv[1] if len(sys.argv) > 1 else "build/simple.vcd"
out = sys.argv[2] if len(sys.argv) > 2 else "docs/uart_frame.png"
frame_idx = int(sys.argv[3]) if len(sys.argv) > 3 else 2        # 0x55 (3rd byte) by default
BIT_NS = 48 * 10                                                # 48 clk * 10 ns

WANT = ["tx_valid", "tx_ready", "txd", "rx_valid"]
ids, sig, scope = {}, {n: [] for n in WANT}, []
with open(vcd) as f:
    for line in f:
        t = line.split()
        if not t:
            continue
        if t[0] == "$scope":
            scope.append(t[2])
        elif t[0] == "$upscope":
            scope.pop()
        elif t[0] == "$var" and len(scope) == 1 and t[4] in WANT:
            ids[t[3]] = t[4]
        elif t[0] == "$enddefinitions":
            break
    now = 0
    for line in f:
        line = line.strip()
        if not line:
            continue
        if line[0] == "#":
            now = int(line[1:])
        elif line[0] in "01xz" and line[1:] in ids:
            sig[ids[line[1:]]].append((now, int(line[0]) if line[0] in "01" else 0))

# the simulation time unit is 1 ps in the VCD -> convert to ns
def ns(t): return t / 1000.0

# find frame start edges on txd (falling edge after >= 9.5 bit-times of the previous start)
starts, last = [], -1e18
prev = 1
for t, v in sig["txd"]:
    if prev == 1 and v == 0 and ns(t) - last > 9.5 * BIT_NS:
        starts.append(ns(t)); last = ns(t)
    prev = v
t0 = starts[frame_idx] - BIT_NS * 0.6
t1 = t0 + BIT_NS * 14.5

def trace(name):
    pts = sig[name]
    xs, ys, cur = [t0], [0], 0
    for t, v in pts:
        if ns(t) <= t0: cur = v; xs[0] = t0; ys[0] = cur; continue
        if ns(t) > t1: break
        xs += [ns(t), ns(t)]; ys += [cur, v]; cur = v
    xs.append(t1); ys.append(cur)
    return xs, ys

fig, axs = plt.subplots(4, 1, figsize=(11, 4.6), sharex=True,
                        gridspec_kw={"height_ratios": [1, 1, 2, 1]})
for ax, name in zip(axs, ["tx_valid", "tx_ready", "txd", "rx_valid"]):
    xs, ys = trace(name)
    ax.step(xs, ys, where="post", lw=1.6, color="#1f74b3")
    ax.set_ylim(-0.3, 1.4); ax.set_yticks([])
    ax.set_ylabel(name, rotation=0, ha="right", va="center", fontsize=9)
    for sp in ("top", "right", "left"): ax.spines[sp].set_visible(False)
ax = axs[2]
s = starts[frame_idx]
labels = ["START", "D0", "D1", "D2", "D3", "D4", "D5", "D6", "D7", "STOP"]
for k, lab in enumerate(labels):
    ax.axvline(s + k * BIT_NS, color="grey", lw=0.6, ls=":")
    ax.text(s + (k + 0.5) * BIT_NS, 1.15, lab, ha="center", fontsize=8)
ax.axvline(s + 10 * BIT_NS, color="grey", lw=0.6, ls=":")
axs[3].set_xlabel("time (ns)    1 UART bit = 480 ns (48 clk) in this testbench")
fig.suptitle("UART TX frame for byte 0x55 (8N1, LSB first) and the loopback rx_valid pulse", fontsize=10)
plt.tight_layout()
plt.savefig(out, dpi=130)
print("wrote", out)
