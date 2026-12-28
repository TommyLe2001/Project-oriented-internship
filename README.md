# Replication code: how the stock market values R&D in EU27 life science firms

Code for the internship report on R&D and Tobin's Q in listed life science firms in the EU27, with Denmark and Belgium compared with the rest of the EU27 (Aarhus University, Department of Economics and Business Economics, January 2027).

## Files

| File | What it does |
|---|---|
| `Do-file.do` | Builds the sample from Compustat Global and runs every table in the paper |
| `figures.py` | Draws Figures 1 to 4 and the country figure of Appendix C2, Part 4, from the CSV files the do-file saves |
| `fx_rates.csv` | ECB annual average exchange rates (units of each currency per euro), used to convert prices and assets to euros |

## Data

The data come from Compustat Global through WRDS and cannot be shared. The paper uses the download of 8 September 2026. Save these two files in one folder:

- `Globalannual.dta`: Fundamentals Annual
- `Securitydaily.dta`: Security Monthly (`gvkey iid datadate prccm cshtrm curcdm tpci`)

Put `fx_rates.csv` from this repository in the same folder.

The sample is listed firms incorporated in an EU27 country with a life science SIC code (2833 to 2836, 3826, 3841, 3842, 3845, 8731) in the fiscal years 2010 to 2025. That gives 5,215 firm-years of 571 firms.

## How to run it

1. Install `winsor2` once: `ssc install winsor2`.
2. Set `global path` at the top of `Do-file.do` to the folder with the data.
3. Run the do-file from top to bottom (Stata 16 or newer). The output goes to `replication_log.txt` in the folder `output`.
4. Draw the figures: `python figures.py path/to/output` (needs `pandas` and `matplotlib`).

The cluster bootstrap in Section 7 uses 9,999 replications, as in the paper, and takes several hours. With `global reps 20` the whole file runs in a few minutes. Only the bootstrap p-values and intervals change, and the seeds are fixed, so a full run gives the paper's numbers.

## Where the results are

The do-file follows the order of the paper. A contents list and the main variable names are at the top, and every block starts with a numbered header (3.2, 4.1, ...) that names the table or appendix and the column it produces. The results can be read straight off the regression output in the log.

| Section of the do-file | Output in the paper |
|---|---|
| 1. Sample | Appendix A1, Part 1 (number of firms after each step) |
| 2. Descriptive statistics | Table 1, Figure 1, Appendices A1 (Part 2), A3 and A4 |
| 3. H1 | Table 2, Figure 2, Appendices B1, B2 and B3 |
| 4. H2 | Table 3, Figure 3, Appendices C1 and C2 (including the country figure in Part 4) |
| 5. H3 | Table 4, Figure 4, Appendix D1 |
| 6. Robustness | Appendices E1, E2 and E3 |
| 7. Cluster bootstrap | the bootstrap p-values and intervals in Tables 2 and 3 and Appendices B1, B3, C1 and E3 |

## Methods in brief

- **Tobin's Q** follows Chung and Pruitt (1994), with the December closing price of one common-stock listing per firm-year.
- **R&D intensity** is R&D expense over total assets, with missing R&D set to zero.
- **Controls** are size (log of total assets in euros), ROA and cash holdings. Ratios are winsorised at the 1st and 99th percentiles.
- **Models** have firm and year fixed effects, with standard errors clustered by firm. The lag models add up to three lags of R&D, and the tables report the sums over the lags.
- **HHIs** are the sums of the squared shares of the listed firms incorporated in a country in a year.
- **Bootstrap** draws firms with replacement. It gives bootstrap-t p-values for single coefficients, Wald p-values for joint tests and percentile intervals for the turning point.
