"""Render before/after RSS comparison charts for PR #398."""
import csv
import pathlib

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

OUT = pathlib.Path("/tmp/xk6-build")


def load(path):
    xs, ys = [], []
    with open(path) as f:
        reader = csv.DictReader(f)
        for row in reader:
            xs.append(float(row["elapsed_s"]))
            ys.append(float(row["rss_mb"]))
    return xs, ys


def chart(before_csv, after_csv, title, subtitle, out_png, before_label, after_label):
    bx, by = load(OUT / before_csv)
    ax, ay = load(OUT / after_csv)

    fig, ax_ = plt.subplots(figsize=(10, 6), dpi=130)
    fig.suptitle(title, fontsize=13, weight="bold", x=0.06, y=0.97, ha="left")
    fig.text(0.06, 0.925, subtitle, fontsize=9.5, color="#555", ha="left")

    ax_.plot(bx, by, color="#d62728", lw=2.2, label=before_label)
    ax_.plot(ax, ay, color="#2ca02c", lw=2.2, label=after_label)

    ax_.set_xlabel("elapsed time (s)")
    ax_.set_ylabel("process RSS (MiB)")
    ax_.grid(True, ls="--", alpha=0.35)
    ax_.legend(loc="upper left", framealpha=0.95)
    ax_.set_xlim(0, max(max(bx), max(ax)) * 1.02)
    ax_.set_ylim(0, max(max(by), max(ay)) * 1.15)

    # Annotate peaks
    bpeak = max(by); bpeak_t = bx[by.index(bpeak)]
    apeak = max(ay); apeak_t = ax[ay.index(apeak)]
    span = max(max(by), max(ay)) - min(min(by), min(ay))
    ax_.annotate(f"BEFORE peak: {bpeak:.0f} MiB",
                 xy=(bpeak_t, bpeak), xytext=(bpeak_t - 15, bpeak + span * 0.06),
                 color="#d62728", fontsize=10, weight="bold")
    ax_.annotate(f"AFTER peak: {apeak:.0f} MiB",
                 xy=(apeak_t, apeak), xytext=(apeak_t - 15, apeak - span * 0.12),
                 color="#2ca02c", fontsize=10, weight="bold")

    fig.tight_layout(rect=[0, 0, 1, 0.91])
    fig.savefig(OUT / out_png, bbox_inches="tight")
    plt.close(fig)
    print(f"wrote {out_png}")


chart(
    "before_nogc.csv",
    "after_nogc.csv",
    "xk6-kafka protobuf serialize/deserialize — RSS over time (GOGC=off)",
    "500 iters/s × 60s · GOGC=off isolates allocation churn from GC reclamation",
    "rss_nogc.png",
    before_label="BEFORE (main @ d87e394, no cache)",
    after_label="AFTER (perf/protobuf-descriptor-cache)",
)

chart(
    "before_gc.csv",
    "after_gc.csv",
    "xk6-kafka protobuf serialize/deserialize — RSS over time (default GC)",
    "500 iters/s × 60s · default GOGC · GC keeps RSS flat in both; see GC cycle count below",
    "rss_gc.png",
    before_label="BEFORE (879 GC cycles in 60s)",
    after_label="AFTER (101 GC cycles in 60s)",
)
