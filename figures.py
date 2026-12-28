"""
Figures 1 to 4 of the paper and the country figure of Appendix C2, Part 4, drawn from the files that replication.do writes to the output folder.

Usage:  python figures.py [output folder]      (default: ./output)
Needs:  pandas, matplotlib
Writes: figure1_q_by_year.png, figure2_predicted_q.png, figure3_group_means.png, figure4_hhi_effects.png,
        figure_c2_country.png (Appendix C2, Part 4)
"""
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
from matplotlib.patches import Patch
import pandas as pd

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("output")

plt.rcParams.update({
    "font.size": 9, "axes.titlesize": 9.5, "axes.titleweight": "bold", "axes.titlelocation": "left",
    "axes.spines.top": False, "axes.spines.right": False, "axes.grid": True, "axes.grid.axis": "y",
    "grid.color": "#dddddd", "grid.linewidth": 0.6, "legend.frameon": True, "legend.edgecolor": "black",
    "legend.fancybox": False, "savefig.dpi": 300,
})

# the three country groups, in black and white
GROUPS = {
    "Denmark":          dict(color="black",   ls="-",  marker="o", ms=5),
    "Belgium":          dict(color="#888888", ls="--", marker="D", ms=4.5),
    "Rest of the EU27": dict(color="#444444", ls=":",  marker="^", ms=5),
}


def figure1():
    d = pd.read_csv(OUT / "fig1_q_by_year.csv")
    fig, axes = plt.subplots(2, 1, figsize=(6.3, 7.2), sharex=False)
    for ax, col, title in zip(axes, ["mean_q", "median_q"], ["A. Mean Tobin's Q", "B. Median Tobin's Q"]):
        for g, st in GROUPS.items():
            s = d[d.country_group == g].sort_values("year")
            ax.plot(s.year, s[col], label=g, lw=1.6, **st)
        ax.set_title(title)
        ax.set_ylim(0, 8)
        ax.set_xticks(range(2010, 2026, 5))
    axes[1].set_xlabel("Fiscal year")
    fig.text(0.02, 0.55, "Tobin's Q", rotation=90, va="center")
    handles = [Line2D([], [], lw=1.6, **st) for st in GROUPS.values()]
    fig.legend(handles, GROUPS.keys(), loc="lower center", ncol=3, bbox_to_anchor=(0.5, 0.0))
    fig.tight_layout(rect=(0.04, 0.06, 1, 1))
    fig.savefig(OUT / "figure1_q_by_year.png")
    plt.close(fig)


def figure2():
    a = pd.read_csv(OUT / "fig2_panel_a.csv")
    b = pd.read_csv(OUT / "fig2_panel_b.csv")
    c = pd.read_csv(OUT / "fig2_panel_c.csv")
    info = pd.read_csv(OUT / "fig2_info.csv").iloc[0]
    p95, tp_a, tp_b = float(info.p95), float(info.tp_a), float(info.tp_b)

    fig, axes = plt.subplots(3, 1, figsize=(6.3, 8.3), gridspec_kw=dict(height_ratios=[1, 1, 0.75]))
    panels = [(a, tp_a, "A. Preferred model with firm and year fixed effects (Table 2, column 2)"),
              (b, tp_b, "B. Long-run effect with three lags (Table 2, column 6)")]
    for ax, (d, tp, title) in zip(axes[:2], panels):
        ax.fill_between(d.rd, d.ll, d.ul, color="#d4d4d4", lw=0)
        ax.plot(d.rd, d.pred, color="black", lw=1.8)
        ymin = d.pred[(d.rd - tp).abs().idxmin()]
        ax.plot([tp], [ymin], "o", color="black", mfc="white", ms=5, mew=1.2)
        ax.annotate(f"{tp:.2f}", (tp, ymin), textcoords="offset points", xytext=(0, -13), ha="center", fontsize=8)
        ax.axvline(p95, color="#555555", ls="--", lw=1)
        ax.set_xlim(0, 1.5)
        ax.set_ylim(0, 10)
        ax.set_ylabel("Predicted Tobin's Q")
        ax.set_title(title)

    ax = axes[2]
    cut = 16
    shares = c.share * 100
    ax.bar(c.bin_lo + 0.025, shares.clip(upper=cut), width=0.048, color="#9a9a9a")
    first = shares.iloc[0]
    if first > cut:
        ax.text(0.06, cut - 1.5, f"{first:.0f}% (bar cut off)", fontsize=8)
    top = c.iloc[-1]
    ax.text(1.47, 4, f"{int(top.firmyears)} firm-years\nat the upper limit", ha="right", fontsize=7.5, color="#555555")
    ax.axvline(p95, color="#555555", ls="--", lw=1)
    ax.set_xlim(0, 1.5)
    ax.set_ylim(0, cut)
    ax.set_ylabel("Share of\nfirm-years (%)")
    ax.set_xlabel("R&D / total assets")
    ax.set_title("C. Distribution of R&D / assets in the regression sample")

    handles = [Line2D([], [], color="black", lw=1.8), Patch(color="#d4d4d4"),
               Line2D([], [], marker="o", color="black", mfc="black", ls=""),
               Line2D([], [], color="#555555", ls="--", lw=1)]
    labels = ["Predicted Tobin's Q", "95% confidence interval", f"Minimum of the curve ({tp_a:.2f})",
              f"95th percentile of R&D / assets ({p95:.2f})"]
    fig.legend(handles, labels, loc="lower center", ncol=2, fontsize=8, bbox_to_anchor=(0.5, 0.0))
    fig.tight_layout(rect=(0, 0.06, 1, 1))
    fig.savefig(OUT / "figure2_predicted_q.png")
    plt.close(fig)


def figure3():
    d = pd.read_csv(OUT / "fig3_group_means.csv")
    labels = ["Zero", "Up to\n0.024", "0.024 to\n0.059", "0.059 to\n0.125", "0.125 to\n0.32", "0.32 to\n0.5",
              "0.5 to\n0.75", "Above\n0.75"]
    fig, ax = plt.subplots(figsize=(6.3, 5.2))
    handles, names = [], []
    for g, st in GROUPS.items():
        s = d[d.country_group == g].sort_values("set")
        n = int(s.firmyears.sum())
        s = s[s.firmyears >= 5]                     # a group is drawn only in sets with five firm-years or more
        ax.plot(s.set, s.mean_q, lw=2, **st)
        handles.append(Line2D([], [], lw=2, **st))
        names.append(f"{g} (n = {n:,})")
    ax.set_xticks(range(8))
    ax.set_xticklabels(labels)
    ax.set_ylim(0, 8)
    ax.set_xlabel("R&D / total assets")
    ax.set_ylabel("Mean Tobin's Q")
    fig.legend(handles, names, loc="lower center", ncol=3, bbox_to_anchor=(0.5, 0.0))
    fig.tight_layout(rect=(0, 0.07, 1, 1))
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
    fig, axes = plt.subplots(5, 1, figsize=(6.3, 9.2), sharex=True)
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
        ax.set_title(title, fontsize=8.5)
        ax.text(1.0, 1.02, f"0.9 or above in {share * 100:.0f}% of firm-years", transform=ax.transAxes,
                ha="right", fontsize=7, color="#555555")
        ax.set_ylim(-6, 10)
        ax.set_yticks([-4, 0, 4, 8])
    axes[-1].set_xticks(range(5))
    axes[-1].set_xticklabels(groups)
    axes[-1].text(0, -0.36, "All firm-years", transform=axes[-1].get_xaxis_transform(), ha="center", fontsize=7.5, color="#555555")
    axes[-1].text(2.5, -0.36, "Common sample", transform=axes[-1].get_xaxis_transform(), ha="center", fontsize=7.5, color="#555555")
    fig.text(0.015, 0.53, "Effect of R&D / assets on Tobin's Q", rotation=90, va="center")
    handles = [Line2D([], [], ls="", ms=5, **st) for st in marks.values()]
    fig.legend(handles, ["HHI of 0.3", "HHI of 0.6", "HHI of 0.9"], loc="lower center", ncol=3,
               bbox_to_anchor=(0.5, 0.0))
    fig.tight_layout(rect=(0.03, 0.06, 1, 1))
    fig.savefig(OUT / "figure4_hhi_effects.png")
    plt.close(fig)


def figure_c2():
    """Appendix C2, Part 4: mean Tobin's Q against mean R&D / assets by country, bubbles sized by firm-years."""
    d = pd.read_csv(OUT / "fig_c2_country.csv")
    size = lambda n: n / d.firmyears.max() * 600 + 10
    fig, ax = plt.subplots(figsize=(6.3, 4.2))
    other = ~d.fic.isin(["DNK", "BEL"])
    ax.scatter(d.mean_rd[other], d.mean_q[other], s=size(d.firmyears[other]),
               facecolor="#c8c8c8", edgecolor="#444444", lw=0.6, zorder=2)
    for code, col, mk, k in [("DNK", "black", "o", 1.0), ("BEL", "#666666", "D", 1.6)]:
        r = d[d.fic == code]
        ax.scatter(r.mean_rd, r.mean_q, s=size(r.firmyears) * k, facecolor=col, edgecolor="black",
                   lw=0.8, marker=mk, zorder=3)
    # label positions chosen by hand so that the codes do not overlap (Lithuania and Romania share one)
    pos = {"SWE": (0.105, 4.6), "FRA": (0.196, 2.12), "DEU": (0.112, 2.12), "POL": (0.058, 3.25),
           "DNK": (0.168, 5.5), "BEL": (0.228, 2.32), "NLD": (0.235, 3.45), "FIN": (0.312, 5.1),
           "ITA": (0.040, 2.12), "ESP": (0.079, 1.70), "IRL": (0.078, 2.80), "AUT": (0.152, 3.05),
           "BGR": (0.008, 2.40), "GRC": (0.022, 0.86), "HUN": (0.037, 1.38), "LVA": (0.018, 0.66),
           "SVN": (0.068, 1.12), "HRV": (0.006, 0.38), "SVK": (0.008, 1.84), "LUX": (0.405, 1.58)}
    for _, r in d.iterrows():
        if r.fic in pos:
            ax.text(*pos[r.fic], r.fic, fontsize=7.5, zorder=4,
                    fontweight="bold" if r.fic in ("DNK", "BEL") else "normal")
    ax.text(-0.017, 1.38, "LTU, ROU", fontsize=7.5, zorder=4)
    ax.set_xlabel("Mean R&D / assets")
    ax.set_ylabel("Mean Tobin's Q")
    ax.set_xlim(-0.02, 0.47)
    ax.set_ylim(0, 6.2)
    ax.grid(axis="x", color="#dddddd", linewidth=0.6)
    for n in (50, 250, 1000):
        ax.scatter([], [], s=size(n), facecolor="#c8c8c8", edgecolor="#444444", lw=0.6, label=f"{n:,} firm-years")
    ax.legend(loc="upper right", labelspacing=1.2, borderpad=0.8, fontsize=7.5, handletextpad=1.2)
    fig.tight_layout()
    fig.savefig(OUT / "figure_c2_country.png")
    plt.close(fig)


if __name__ == "__main__":
    for f in (figure1, figure2, figure3, figure4, figure_c2):
        f()
        print("done:", f.__name__)
