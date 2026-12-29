"""
Figures 1 to 4 of the paper, drawn from the files that Do-file.do writes to the output folder.

Usage:  python figures.py [output folder]      (default: ./output)
Needs:  pandas, matplotlib
Writes: figure1_q_by_year.png, figure2_predicted_q.png, figure3_group_means.png, figure4_hhi_effects.png
"""
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch
import pandas as pd

WIDTH = 6.27      # inches, the full text width of the paper
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("output")

plt.rcParams.update({
    "font.size": 8, "axes.titlesize": 8.5, "axes.titleweight": "bold", "axes.titlelocation": "left",
    "axes.spines.top": False, "axes.spines.right": False, "axes.grid": True, "axes.grid.axis": "y",
    "grid.color": "#dddddd", "grid.linewidth": 0.6, "legend.frameon": True, "legend.edgecolor": "black",
    "legend.fancybox": False, "axes.axisbelow": True, "savefig.dpi": 300,
})

# the three country groups, in black and white
GROUPS = {
    "Denmark":          dict(color="black",   ls="-",  marker="o", ms=5),
    "Belgium":          dict(color="#888888", ls="--", marker="D", ms=4.5),
    "Rest of the EU27": dict(color="#444444", ls=":",  marker="^", ms=5),
}


def figure1():
    d = pd.read_csv(OUT / "fig1_q_by_year.csv")
    fig, axes = plt.subplots(2, 1, figsize=(WIDTH, 8.85), sharex=False)
    for ax, col, title in zip(axes, ["mean_q", "median_q"], ["A. Mean Tobin's Q", "B. Median Tobin's Q"]):
        for g, st in GROUPS.items():
            s = d[d.country_group == g].sort_values("year")
            ax.plot(s.year, s[col], label=g, lw=1.6, **st)
        ax.set_title(title)
        ax.set_ylim(0, 8)
        ax.set_yticks(range(0, 9, 2))
        ax.set_xticks(range(2010, 2026, 5))
    axes[1].set_xlabel("Fiscal year")
    fig.text(0.002, 0.55, "Tobin's Q", rotation=90, va="center")
    handles = [Line2D([], [], lw=1.6, **st) for st in GROUPS.values()]
    fig.legend(handles, GROUPS.keys(), loc="lower center", ncol=3, bbox_to_anchor=(0.5, 0.002))
    fig.tight_layout(pad=0.15, h_pad=2, rect=(0.03, 0.045, 1, 1))
    fig.savefig(OUT / "figure1_q_by_year.png")
    plt.close(fig)


def figure2():
    a = pd.read_csv(OUT / "fig2_panel_a.csv")
    b = pd.read_csv(OUT / "fig2_panel_b.csv")
    c = pd.read_csv(OUT / "fig2_panel_c.csv")
    info = pd.read_csv(OUT / "fig2_info.csv").iloc[0]
    p95, tp_a, tp_b = float(info.p95), float(info.tp_a), float(info.tp_b)

    # Panels A and B side by side, Panel C below across the full width
    fig = plt.figure(figsize=(WIDTH, 4.52))
    grid = fig.add_gridspec(2, 2, height_ratios=[1, 0.62])
    axes = [fig.add_subplot(grid[0, 0]), fig.add_subplot(grid[0, 1]), fig.add_subplot(grid[1, :])]
    panels = [(a, tp_a, "A. Preferred model (column 2)"), (b, tp_b, "B. Long run, three lags (column 6)")]
    for ax, (d, tp, title) in zip(axes[:2], panels):
        ax.fill_between(d.rd, d.ll, d.ul, color="#d4d4d4", lw=0)
        ax.plot(d.rd, d.pred, color="black", lw=1.8)
        ymin = d.pred[(d.rd - tp).abs().idxmin()]
        ax.plot([tp], [ymin], "o", color="black", mfc="black", ms=5)
        ax.annotate(f"{tp:.2f}", (tp, ymin), textcoords="offset points", xytext=(0, -12), ha="center", fontsize=7.5)
        ax.axvline(p95, color="#555555", ls="--", lw=1)
        ax.set_xlim(0, 1.5)
        ax.set_xticks([i * 0.25 for i in range(7)])
        ax.set_xticklabels(["0", "0.25", "0.5", "0.75", "1", "1.25", "1.5"])
        ax.set_xlabel("R&D / assets")
        ax.set_ylim(0, 10)
        ax.set_title(title)
    axes[0].set_ylabel("Predicted Tobin's Q")

    ax = axes[2]
    cut = 16
    shares = c.share * 100
    ax.bar(c.bin_lo + 0.025, shares.clip(upper=cut), width=0.048, color="#9a9a9a")
    first = shares.iloc[0]
    if first > cut:
        ax.text(0.06, cut - 1.8, f"{first:.0f}% (bar cut off)", fontsize=7.5,
                bbox=dict(facecolor="white", edgecolor="none", pad=0.8))
        for y in (9.6, 10.8):                      # white strokes mark the cut bar
            ax.plot([-0.002, 0.052], [y, y + 0.9], color="white", lw=1.6)
    top = c.iloc[-1]
    ax.text(1.47, 4, f"{int(top.firmyears)} firm-years\nat the upper limit", ha="right", fontsize=7.5, color="#555555")
    ax.axvline(p95, color="#555555", ls="--", lw=1)
    ax.set_xlim(0, 1.5)
    ax.set_xticks([i * 0.25 for i in range(7)])
    ax.set_xticklabels(["0", "0.25", "0.5", "0.75", "1", "1.25", "1.5"])
    ax.set_ylim(0, cut)
    ax.set_yticks([0, 5, 10, 15])
    ax.set_ylabel("Share of\nfirm-years (%)")
    ax.set_xlabel("R&D / assets")
    ax.set_title("C. Distribution of R&D / assets in the regression sample")

    handles = [Line2D([], [], color="black", lw=1.8), Patch(color="#d4d4d4"),
               Line2D([], [], marker="o", color="black", mfc="black", ls=""),
               Line2D([], [], color="#555555", ls="--", lw=1)]
    labels = ["Predicted Tobin's Q", "95% confidence interval", f"Minimum ({tp_a:.2f})",
              f"95th percentile ({p95:.2f})"]
    fig.legend(handles, labels, loc="lower center", ncol=4, fontsize=7.5, columnspacing=1.6, bbox_to_anchor=(0.5, 0.002))
    fig.tight_layout(pad=0.15, h_pad=1.3, w_pad=2, rect=(0, 0.068, 1, 1))
    fig.savefig(OUT / "figure2_predicted_q.png")
    plt.close(fig)


def figure3():
    """Panel A: mean Tobin's Q in eight sets of R&D by country group. Panel B: country means, bubbles sized by firm-years."""
    fig, (ax, bx) = plt.subplots(2, 1, figsize=(WIDTH, 6.55), gridspec_kw=dict(height_ratios=[1, 1.12]))

    # Panel A
    d = pd.read_csv(OUT / "fig3_group_means.csv")
    labels = ["Zero", "Up to\n0.024", "0.024 to\n0.059", "0.059 to\n0.125", "0.125 to\n0.32", "0.32 to\n0.5",
              "0.5 to\n0.75", "Above\n0.75"]
    handles, names = [], []
    for g, st in GROUPS.items():
        s = d[d.country_group == g].sort_values("set")
        n = int(s.firmyears.sum())
        s = s[s.firmyears >= 5]                     # a group is drawn only in sets with five firm-years or more
        ax.plot(s.set, s.mean_q, lw=1.6, **st)
        handles.append(Line2D([], [], lw=1.6, **st))
        names.append(f"{g} (n = {n:,})")
    ax.set_xticks(range(8))
    ax.set_xticklabels(labels)
    ax.set_ylim(0, 8.2)
    ax.set_yticks(range(0, 9, 2))
    ax.set_xlabel("R&D / assets")
    ax.set_ylabel("Mean Tobin's Q")
    ax.set_title("A. By R&D intensity and country group")
    ax.legend(handles, names, loc="upper center", bbox_to_anchor=(0.53, 1.0), fontsize=7.5)

    # Panel B
    c = pd.read_csv(OUT / "fig_c2_country.csv")
    size = lambda n: n / c.firmyears.max() * 520 + 10
    other = ~c.fic.isin(["DNK", "BEL"])
    bx.scatter(c.mean_rd[other], c.mean_q[other], s=size(c.firmyears[other]),
               facecolor="#c8c8c8", edgecolor="#444444", lw=0.6, zorder=2)
    for code, col, mk, k in [("DNK", "black", "o", 1.0), ("BEL", "#888888", "D", 1.6)]:
        r = c[c.fic == code]
        bx.scatter(r.mean_rd, r.mean_q, s=size(r.firmyears) * k, facecolor=col, edgecolor="black",
                   lw=0.8, marker=mk, zorder=3)
    # label positions chosen by hand so that the codes do not overlap (Lithuania and Romania share one)
    pos = {"SWE": (0.105, 4.62), "FRA": (0.196, 2.02), "DEU": (0.112, 2.05), "POL": (0.058, 3.25),
           "DNK": (0.168, 5.5), "BEL": (0.228, 2.28), "NLD": (0.235, 3.45), "FIN": (0.312, 5.1),
           "ITA": (0.040, 2.05), "ESP": (0.079, 1.68), "IRL": (0.078, 2.80), "AUT": (0.152, 3.05),
           "BGR": (0.008, 2.40), "GRC": (0.022, 0.86), "HUN": (0.037, 1.38), "LVA": (0.018, 0.62),
           "SVN": (0.068, 1.10), "HRV": (0.006, 0.30), "SVK": (0.008, 1.84), "LUX": (0.405, 1.58)}
    for _, r in c.iterrows():
        if r.fic in pos:
            bx.text(*pos[r.fic], r.fic, fontsize=7.5, zorder=4,
                    fontweight="bold" if r.fic in ("DNK", "BEL") else "normal")
    bx.text(-0.017, 1.38, "LTU, ROU", fontsize=7.5, zorder=4)
    bx.set_xlabel("Mean R&D / assets")
    bx.set_ylabel("Mean Tobin's Q")
    bx.set_title("B. By country")
    bx.set_xlim(-0.02, 0.47)
    bx.set_ylim(0, 6.2)
    bx.set_yticks(range(0, 7, 2))
    bx.grid(axis="x", color="#dddddd", linewidth=0.6)
    for n in (50, 250, 1000):
        bx.scatter([], [], s=size(n), facecolor="#c8c8c8", edgecolor="#444444", lw=0.6, label=f"{n:,} firm-years")
    bx.legend(loc="upper right", labelspacing=1.1, borderpad=0.8, fontsize=7.5, handletextpad=1.2)

    fig.tight_layout(pad=0.15, h_pad=1.8)
    fig.savefig(OUT / "figure3_group_means.png")
    plt.close(fig)


def figure4():
    d = pd.read_csv(OUT / "fig4_effects.csv")
    d["ll"] = d.b - 1.96 * d.se
    d["ul"] = d.b + 1.96 * d.se
    measures = [("sales", "HHI of sales"), ("mv", "HHI of market value"), ("at", "HHI of total assets"),
                ("tg", "HHI of tangible assets"), ("emp", "HHI of employees")]
    marks = {0.3: dict(marker="o", mfc="white", mec="black"),
             0.6: dict(marker="s", mfc="#999999", mec="black"),
             0.9: dict(marker="D", mfc="black", mec="black")}
    offset = {0.3: -0.22, 0.6: 0.0, 0.9: 0.22}
    groups = ["No lags", "No lags", "1 lag", "2 lags", "3 lags"]
    fig, axes = plt.subplots(5, 1, figsize=(WIDTH, 8.5), sharex=True)
    for ax, (m, title) in zip(axes, measures):
        s = d[d.measure == m]
        for h, st in marks.items():
            t = s[s.hhi.round(1) == h].sort_values("col")
            x = t.col - 2 + offset[h]
            ax.errorbar(x, t.b, yerr=[t.b - t.ll, t.ul - t.b], fmt="none", ecolor="black", elinewidth=1, capsize=2)
            ax.plot(x, t.b, ls="", ms=5, **st)
        ax.axhline(0, color="black", lw=0.8)
        ax.axvline(0.5, color="#777777", ls=":", lw=1)
        share = float(s.share.iloc[0])
        ax.set_title(title, fontsize=8)
        ax.text(1.0, 1.02, f"0.9 or above in {share * 100:.0f}% of firm-years", transform=ax.transAxes,
                ha="right", fontsize=7, color="#555555")
        ax.set_ylim(-6, 11)
        ax.set_yticks([-4, 0, 4, 8])
    axes[-1].set_xticks(range(5))
    axes[-1].set_xticklabels(groups)
    axes[-1].text(0, -0.52, "All firm-years", transform=axes[-1].get_xaxis_transform(), ha="center", fontsize=7.5, color="#555555")
    axes[-1].text(2.5, -0.52, "Common sample", transform=axes[-1].get_xaxis_transform(), ha="center", fontsize=7.5, color="#555555")
    axes[-1].plot([0.7, 4.3], [-0.36, -0.36], transform=axes[-1].get_xaxis_transform(), color="#555555", lw=0.8, clip_on=False)
    fig.text(0.002, 0.53, "Effect of R&D / assets on Tobin's Q", rotation=90, va="center")
    handles = [Line2D([], [], ls="", ms=5, **st) for st in marks.values()]
    fig.legend(handles, ["HHI of 0.3", "HHI of 0.6", "HHI of 0.9"], loc="lower center", ncol=3,
               bbox_to_anchor=(0.5, 0.002))
    fig.tight_layout(pad=0.15, h_pad=0.9, rect=(0.024, 0.05, 1, 1))
    fig.savefig(OUT / "figure4_hhi_effects.png")
    plt.close(fig)


if __name__ == "__main__":
    for f in (figure1, figure2, figure3, figure4):
        f()
        print("done:", f.__name__)
