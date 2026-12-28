*==============================================================================
* Replication do-file
* How the stock market values R&D in listed EU27 life science firms,
* with Denmark and Belgium compared with the rest of the EU27
* Tommy, Aarhus University, January 2027
*==============================================================================
* Data, saved in $path:
*   Globalannual.dta    Compustat Global, Fundamentals Annual (WRDS, 8 September 2026)
*   Securitydaily.dta   Compustat Global, Security Monthly (monthly prices)
*   fx_rates.csv        ECB annual average exchange rates (in this repository)
* Package: winsor2 (ssc install winsor2)
*
* Contents
*   1. Sample and variables          Appendix A1, Part 1
*   2. Descriptive statistics        Table 1, Figure 1; Appendices A1 Part 2, A3, A4
*   3. H1: R&D and Tobin's Q         Table 2, Figure 2; Appendices B1, B2, B3
*   4. H2: Denmark and Belgium       Table 3, Figure 3; Appendices C1, C2
*   5. H3: market concentration      Table 4, Figure 4; Appendix D1
*   6. Robustness                    Appendices E1, E2, E3
*   7. Cluster bootstrap             bootstrap p-values in Tables 2, 3; Appendices B1, B3, C1, E3
*
* Main variables
*   tobinq           Tobin's Q (Chung and Pruitt, 1994)
*   rd, rd_sq        R&D / total assets and its square
*   rd_dk, rd_be     R&D x Denmark, R&D x Belgium
*   hhi_sales        HHI of sales; rd_hhi = R&D x HHI of sales. The other HHIs are
*                    hhi_mv, hhi_at, hhi_tg and hhi_emp (market value, total assets,
*                    tangible assets, employees)
*   rd_l1 ... rd_l4  R&D in year t-1 ... t-4 (rdsq_l1 is its square, rddk_l1 x Denmark, ...)
*   reg_samp         regression sample (5,215 firm-years)
*   s_common         common sample of the lag models (R&D for t to t-3)
*
* The file runs from top to bottom, and the tables can be read off the output. The
* bootstrap in Section 7 uses 9,999 draws, as in the paper, and takes several hours.
* With reps = 20 the file runs in a few minutes and only the bootstrap numbers change.
*==============================================================================

clear all
postutil clear                  // closes post files left open by a stopped run
set more off
version 16

global path     "C:/Users/tommy/Desktop/praktikrapport"
global out      "$path/output"
global reps     9999
global seed     20261117
global controls "size_eur roa cash_holdings"

cd "$path"
capture mkdir "$out"
capture log close
log using "$out/replication_log.txt", text replace


*==============================================================================
* 1. SAMPLE AND VARIABLES (APPENDIX A1, PART 1)
*==============================================================================

*------------------------------------------------------------------------------
* 1.1 Fundamentals: the sample steps of Appendix A1, Part 1
*------------------------------------------------------------------------------
use "Globalannual.dta", clear
keep if indfmt == "INDL" & datafmt == "HIST_STD" & consol == "C"
codebook gvkey, compact                                    // all firms

* EU27 countries of incorporation
keep if strpos(" AUT BEL BGR HRV CYP CZE DNK EST FIN FRA DEU GRC HUN IRL ITA LVA LTU LUX MLT NLD POL PRT ROU SVK SVN ESP SWE ", " " + fic + " ")
codebook gvkey, compact

* life science SIC codes
keep if strpos(" 2833 2834 2835 2836 8731 3826 3841 3842 3845 ", " " + sic + " ")
codebook gvkey, compact

keep if fyear >= 2010 & fyear <= 2025
codebook gvkey, compact

drop if missing(at) | at <= 0
codebook gvkey, compact

* a fiscal year that appears twice after a change of year-end: keep the December statement
duplicates tag gvkey fyear, gen(dup)
keep if dup == 0 | fyr == 12
drop dup
codebook gvkey, compact                                    // cleaned fundamentals

save "$out/fundamentals.dta", replace
keep gvkey
duplicates drop
save "$out/gvkeys.dta", replace


*------------------------------------------------------------------------------
* 1.2 Share prices and exchange rates
*------------------------------------------------------------------------------
* December prices of every common-stock listing of the sample firms
use "Securitydaily.dta", clear
merge m:1 gvkey using "$out/gvkeys.dta", keep(match) nogen
keep if tpci == "0"
gen year = year(datadate)
keep if month(datadate) == 12
* one row per listing and year: a price first, then the latest date, highest volume, highest price
gen byte has_price = !missing(prccm)
gen double volume = cond(missing(cshtrm), -1, cshtrm)
bysort gvkey iid year (has_price datadate volume prccm curcdm): keep if _n == _N
keep gvkey iid year prccm curcdm cshtrm
save "$out/december_prices.dta", replace

* ECB annual average exchange rates (units of the currency per euro)
import delimited using "fx_rates.csv", clear asdouble stringcols(1)
rename (ccy rate) (curcd eur_rate)
save "$out/fx_reporting.dta", replace
rename (curcd eur_rate) (curcdm eur_rate_price)
save "$out/fx_price.dta", replace


*------------------------------------------------------------------------------
* 1.3 One listing per firm-year, Tobin's Q and the other variables
*------------------------------------------------------------------------------
* one listing per firm-year: a usable price first, then the highest volume, then the reporting
* currency, then the lowest listing id. A price in another currency is converted to the reporting one.
use "$out/fundamentals.dta", clear
gen year = fyear
joinby gvkey year using "$out/december_prices.dta", unmatched(master)
merge m:1 curcd  fyear using "$out/fx_reporting.dta", keep(master match) nogen
merge m:1 curcdm fyear using "$out/fx_price.dta",     keep(master match) nogen
gen byte same_ccy = curcdm == curcd & !missing(prccm)
gen double px_fx = cond(same_ccy, 1, eur_rate / eur_rate_price) if !missing(prccm)
gen byte px_ok = !missing(prccm) & !missing(px_fx)
gen double volume = cond(missing(cshtrm), -1, cshtrm)
egen long iid_code = group(iid)
gen long neg_iid = -iid_code
bysort gvkey year (px_ok volume same_ccy neg_iid): keep if _n == _N
keep if _merge == 3
drop _merge
codebook gvkey, compact                                    // with a December listing
count if px_ok & !same_ccy                                 // prices converted from another currency

* Tobin's Q (Chung and Pruitt, 1994)
gen mktval = prccm * px_fx * cshoi
drop if missing(mktval)
codebook gvkey, compact                                    // analysis dataset

gen dt     = dltt + dlc
gen tobinq = (mktval + dt) / at

* R&D (missing R&D set to zero) and the other variables
gen byte xrd_miss = missing(xrd)
replace xrd = 0 if missing(xrd)
gen rd_intensity_assets = xrd / at
gen rd_intensity_sales  = xrd / sale
gen leverage        = dt / at
gen roa             = oiadp / at
gen cash_holdings   = che / at
gen capex_intensity = capx / at
gen at_eur          = at / eur_rate
gen size_eur        = ln(at_eur)
gen double mktval_eur = mktval / eur_rate
encode gvkey, gen(firm_id)
xtset firm_id year
gen sales_growth = (sale - L.sale) / L.sale
gen denmark = fic == "DNK"
gen belgium = fic == "BEL"
gen country_group = cond(denmark, "Denmark", cond(belgium, "Belgium", "Rest of the EU27"))
gen tangibility       = ppent / at
gen intangibles_ratio = intan / at
gen sga_intensity     = xsga / sale
gen gross_margin      = (sale - cogs) / sale
gen log_emp           = ln(emp)
gen dividend_payer    = dvc > 0 & !missing(dvc)
gen mtb_pos           = mktval / ceq if ceq > 0

* keep raw copies, then winsorise at the 1st and 99th percentiles
foreach v in tobinq rd_intensity_assets roa cash_holdings {
    gen double `v'_raw = `v'
}
winsor2 tobinq rd_intensity_assets rd_intensity_sales leverage roa sales_growth cash_holdings ///
    capex_intensity tangibility intangibles_ratio sga_intensity gross_margin log_emp mtb_pos, cuts(1 99) replace

* R&D relative to tangible assets (total assets minus intangible assets), Appendix E3
gen double at_tg = at - intan if !missing(intan) & at - intan > 0
gen double at_tg_eur = at_tg / eur_rate
gen double rd_intensity_tang = xrd / at_tg
winsor2 rd_intensity_tang, cuts(1 99) replace


*------------------------------------------------------------------------------
* 1.4 HHIs
*------------------------------------------------------------------------------
* HHIs: sum of the squared shares of the listed firms incorporated in a country in a year
gen double sale_eur = sale / eur_rate
gen double emp_pos  = emp if emp > 0
foreach h in sales mv at tg emp {
    if "`h'" == "sales" local x "sale_eur"
    if "`h'" == "mv"    local x "mktval_eur"
    if "`h'" == "at"    local x "at_eur"
    if "`h'" == "tg"    local x "at_tg_eur"
    if "`h'" == "emp"   local x "emp_pos"
    bysort fic year: egen double total = total(`x')
    gen double share_sq = (`x' / total)^2
    bysort fic year: egen double hhi_`h' = total(share_sq)
    replace hhi_`h' = . if total == 0
    drop total share_sq
}
bysort fic year: egen n_firms = count(sale_eur)            // firms behind the sales HHI
bysort fic year: gen byte first_cy = _n == 1               // one row per country-year


*------------------------------------------------------------------------------
* 1.5 Regression sample and the variables of the models
*------------------------------------------------------------------------------
* the regression sample
gen byte reg_samp = !missing(tobinq, rd_intensity_assets, size_eur, roa, cash_holdings)
codebook gvkey if reg_samp, compact                        // regression sample
tab country_group if reg_samp

* variables of the models: R&D, its square, interactions, lags (rd_l1 = R&D in year t-1)
sort firm_id year
xtset firm_id year
gen double rd     = rd_intensity_assets
gen double rd_sq  = rd^2
gen double rd_dk  = rd * denmark
gen double rd_be  = rd * belgium
gen double rd_hhi = rd * hhi_sales
forvalues j = 1/4 {
    gen double rd_l`j'    = L`j'.rd
    gen double rdsq_l`j'  = rd_l`j'^2
    gen double rddk_l`j'  = rd_l`j' * denmark
    gen double rdbe_l`j'  = rd_l`j' * belgium
    gen double rdhhi_l`j' = rd_l`j' * hhi_sales            // R&D in year t-j times the HHI of year t
}
* R&D times the other HHIs
foreach h in mv at tg emp {
    gen double rd_`h' = rd * hhi_`h'
    forvalues j = 1/3 {
        gen double rd`h'_l`j' = rd_l`j' * hhi_`h'
    }
}
gen byte s_common = reg_samp & !missing(rd_l1, rd_l2, rd_l3)   // common sample of the lag models
gen byte s_lag4   = s_common & !missing(rd_l4)
encode fic, gen(country_id)
egen cy_id = group(fic year)                                 // country-year, for country-by-year effects

save "$out/analysis.dta", replace


*==============================================================================
* 2. DESCRIPTIVE STATISTICS (TABLE 1, FIGURE 1; APPENDICES A1 PART 2, A3, A4)
*==============================================================================

use "$out/analysis.dta", clear
keep if reg_samp


*------------------------------------------------------------------------------
* 2.1 Table 1 and Appendix A3, Part 1: summary statistics
*------------------------------------------------------------------------------
tabstat tobinq rd size_eur roa cash_holdings hhi_sales hhi_mv hhi_at hhi_tg hhi_emp, ///
    by(country_group) stat(mean sd min p50 max n) columns(statistics) format(%9.3f) longstub
tabstat leverage sales_growth tangibility capex_intensity mtb_pos, ///
    by(country_group) stat(n mean p50 min max) columns(statistics) format(%9.3f) longstub
bysort firm_id: gen byte first_firm = _n == 1
tab country_group if first_firm                            // firms per group


*------------------------------------------------------------------------------
* 2.2 Appendix A1, Part 2: R&D reporting
*------------------------------------------------------------------------------
gen rd_reported = cond(xrd_miss, "missing", cond(xrd > 0, "positive", cond(xrd < 0, "negative", "zero")))
tab rd_reported country_group
tabstat rd if !xrd_miss, by(country_group) stat(p50 p75) format(%9.3f)


*------------------------------------------------------------------------------
* 2.3 Appendix A3, Part 2: correlations (* = significant at 5 percent)
*------------------------------------------------------------------------------
pwcorr tobinq rd size_eur roa cash_holdings capex_intensity hhi_sales, star(0.05)


*------------------------------------------------------------------------------
* 2.4 Appendix A3, Part 3: correlations of the HHIs, over firm-years and country-years
*------------------------------------------------------------------------------
corr hhi_sales hhi_mv hhi_at hhi_tg
corr hhi_emp hhi_sales hhi_mv hhi_at hhi_tg
preserve
use "$out/analysis.dta", clear
keep if first_cy
corr hhi_sales hhi_mv hhi_at hhi_tg
corr hhi_emp hhi_sales hhi_mv hhi_at hhi_tg
restore


*------------------------------------------------------------------------------
* 2.5 Appendix A3, Part 4: distribution of the HHIs over the firm-years
*------------------------------------------------------------------------------
tabstat hhi_sales hhi_mv hhi_at hhi_tg hhi_emp, stat(n mean p50 min max) columns(statistics) format(%9.3f)
foreach h in sales mv at tg emp {
    egen band_`h' = cut(hhi_`h'), at(0 0.3 0.6 0.9 2)
    tab band_`h'                                           // shares below 0.3, 0.3 to 0.6, 0.6 to 0.9, 0.9 or above
}


*------------------------------------------------------------------------------
* 2.6 Appendix A3, Parts 5 and 6: HHIs by country, and country-years with an HHI of one
*------------------------------------------------------------------------------
preserve
gen byte one = 1
collapse (sum) firmyears = one (mean) hhi_sales hhi_mv hhi_at hhi_tg hhi_emp, by(fic year)
foreach h in sales mv at tg emp {
    gen byte one_`h' = hhi_`h' == 1 if !missing(hhi_`h')   // a single firm has a positive value
}
* Part 6: country-years with an HHI of one
tabstat one_sales one_mv one_at one_tg one_emp, by(fic) stat(sum) nototal
tabstat one_sales one_mv one_at one_tg one_emp, stat(sum)
* Part 5: mean HHIs over the country-years
collapse (sum) firmyears (count) country_years = year (mean) hhi_sales hhi_mv hhi_at hhi_tg hhi_emp, by(fic)
gsort -firmyears
list, noobs
restore


*------------------------------------------------------------------------------
* 2.7 Appendix A4: the firms
*------------------------------------------------------------------------------
preserve
collapse (count) firmyears = tobinq (first) conm fic, by(firm_id)
sort fic conm
list fic conm firmyears, noobs sepby(fic)
export delimited fic conm firmyears using "$out/tableA4_firms.csv", replace
restore


*------------------------------------------------------------------------------
* 2.8 Figure 1: mean and median Q by year and group
*------------------------------------------------------------------------------
preserve
collapse (mean) mean_q = tobinq (median) median_q = tobinq, by(country_group year)
export delimited using "$out/fig1_q_by_year.csv", replace
restore


*==============================================================================
* 3. H1: R&D AND TOBIN'S Q (TABLE 2, FIGURE 2; APPENDICES B1, B2, B3)
*==============================================================================

use "$out/analysis.dta", clear


*------------------------------------------------------------------------------
* 3.1 Appendix B1, Part 1: pooled, firm effects and between models (columns 1 to 7)
*------------------------------------------------------------------------------
reg tobinq rd $controls if reg_samp, vce(cluster firm_id)                        // (1)
reg tobinq rd rd_sq $controls if reg_samp, vce(cluster firm_id)                  // (2)
test rd rd_sq
reg tobinq rd $controls i.year if reg_samp, vce(cluster firm_id)                 // (3)
reg tobinq rd rd_sq $controls i.year if reg_samp, vce(cluster firm_id)           // (4) = Table 2, column 1
test rd rd_sq
xtreg tobinq rd $controls i.year if reg_samp, fe vce(cluster firm_id)            // (5)
* areg gives the same coefficients as xtreg, fe and the R-squared that includes the firm effects
areg tobinq rd $controls i.year if reg_samp, absorb(firm_id) vce(cluster firm_id)
xtreg tobinq rd rd_sq $controls if reg_samp, be                                  // (7) between estimator
test rd rd_sq


*------------------------------------------------------------------------------
* 3.2 Table 2, column 2: the preferred model (= Appendix B1, column 6)
*     bootstrap p-values and interval: Section 7.1
*------------------------------------------------------------------------------
summarize rd if reg_samp, detail
local p50 = r(p50)
local p75 = r(p75)
local p90 = r(p90)
local p95 = r(p95)
local p99 = r(p99)
local max = r(max)
xtreg tobinq rd rd_sq $controls i.year if reg_samp, fe vce(cluster firm_id)
test rd rd_sq
nlcom -_b[rd] / (2 * _b[rd_sq])                                                  // turning point
local tp = -_b[rd] / (2 * _b[rd_sq])
count if reg_samp & rd > `tp'                                                    // firm-years above it


*------------------------------------------------------------------------------
* 3.3 Appendix B1, Part 2: slopes at percentiles of R&D and the Lind-Mehlum (2010) U-test
*------------------------------------------------------------------------------
lincom rd                                                                        // at zero
foreach p in p50 p75 p90 p95 p99 max {
    local c = 2 * ``p''
    lincom rd + `c' * rd_sq
}
* U-test: the slope must be negative at zero and positive at the top; p = the larger one-sided p-value
foreach top in `max' `p95' {
    lincom rd
    local p_low = ttail(r(df), -r(estimate) / r(se))
    local c = 2 * `top'
    lincom rd + `c' * rd_sq
    local p_high = ttail(r(df), r(estimate) / r(se))
    display "U-test up to " %5.3f `top' ": p = " %5.3f max(`p_low', `p_high')
}
areg tobinq rd rd_sq $controls i.year if reg_samp, absorb(firm_id) vce(cluster firm_id)


*------------------------------------------------------------------------------
* 3.4 Figure 2, Panel A: predicted Q of the preferred model, R&D / assets from 0 to 1.45
*------------------------------------------------------------------------------
xtreg tobinq c.rd##c.rd $controls i.year if reg_samp, fe vce(cluster firm_id)
margins, at(rd = (0(0.05)1.45))
matrix A = r(table)'
local anchor = A[1,1]                                                            // predicted Q at zero R&D
preserve
clear
svmat A, names(col)
gen rd = (_n - 1) * 0.05
rename b pred
export delimited rd pred ll ul using "$out/fig2_panel_a.csv", replace
restore


*------------------------------------------------------------------------------
* 3.5 Table 2, columns 3 to 6, and Appendix B1, Part 3: lags of R&D on the common sample
*     The long-run terms are the sums over the lags. Bootstrap: Section 7.2
*------------------------------------------------------------------------------
egen byte firm_common = tag(firm_id) if s_common
tab country_group if firm_common                                                 // firms in the common sample
xtreg tobinq rd rd_sq $controls i.year if s_common, fe vce(cluster firm_id)                       // (3) no lags
test rd rd_sq
nlcom -_b[rd] / (2 * _b[rd_sq])
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 $controls i.year if s_common, fe vce(cluster firm_id)          // (4) one lag
lincom rd + rd_l1
lincom rd_sq + rdsq_l1
test (rd + rd_l1 = 0) (rd_sq + rdsq_l1 = 0)
test rd_l1 rdsq_l1
nlcom -(_b[rd] + _b[rd_l1]) / (2 * (_b[rd_sq] + _b[rdsq_l1]))
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 $controls i.year if s_common, fe vce(cluster firm_id)   // (5) two lags
lincom rd + rd_l1 + rd_l2
lincom rd_sq + rdsq_l1 + rdsq_l2
test (rd + rd_l1 + rd_l2 = 0) (rd_sq + rdsq_l1 + rdsq_l2 = 0)
test rd_l2 rdsq_l2
nlcom -(_b[rd] + _b[rd_l1] + _b[rd_l2]) / (2 * (_b[rd_sq] + _b[rdsq_l1] + _b[rdsq_l2]))
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 rd_l3 rdsq_l3 $controls i.year if s_common, fe vce(cluster firm_id)   // (6) three lags
lincom rd + rd_l1 + rd_l2 + rd_l3
lincom rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3
test (rd + rd_l1 + rd_l2 + rd_l3 = 0) (rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3 = 0)
test rd_l3 rdsq_l3
nlcom -(_b[rd] + _b[rd_l1] + _b[rd_l2] + _b[rd_l3]) / (2 * (_b[rd_sq] + _b[rdsq_l1] + _b[rdsq_l2] + _b[rdsq_l3]))
local tp6 = -(_b[rd] + _b[rd_l1] + _b[rd_l2] + _b[rd_l3]) / (2 * (_b[rd_sq] + _b[rdsq_l1] + _b[rdsq_l2] + _b[rdsq_l3]))


*------------------------------------------------------------------------------
* 3.6 Figure 2, Panel B: the long-run curve of column 6, starting from Panel A at zero R&D
*------------------------------------------------------------------------------
matrix B = J(30, 4, `anchor')
forvalues i = 2/30 {
    local r  = (`i' - 1) * 0.05
    local r2 = `r'^2
    lincom `r'*rd + `r'*rd_l1 + `r'*rd_l2 + `r'*rd_l3 + `r2'*rd_sq + `r2'*rdsq_l1 + `r2'*rdsq_l2 + `r2'*rdsq_l3
    matrix B[`i', 2] = `anchor' + r(estimate)
    matrix B[`i', 3] = `anchor' + r(lb)
    matrix B[`i', 4] = `anchor' + r(ub)
}
preserve
clear
svmat B
gen rd = (_n - 1) * 0.05
rename (B2 B3 B4) (pred ll ul)
export delimited rd pred ll ul using "$out/fig2_panel_b.csv", replace
* the minima of the two curves and the 95th percentile of R&D, for the figure script
clear
set obs 1
gen tp_a = `tp'
gen tp_b = `tp6'
gen p95  = `p95'
export delimited using "$out/fig2_info.csv", replace
restore


*------------------------------------------------------------------------------
* 3.7 Notes to Appendix B1, Part 3: the lag models on larger samples
*------------------------------------------------------------------------------
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 $controls i.year if reg_samp, fe vce(cluster firm_id)
lincom rd_sq + rdsq_l1
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 $controls i.year if reg_samp, fe vce(cluster firm_id)
lincom rd_sq + rdsq_l1 + rdsq_l2


*------------------------------------------------------------------------------
* 3.8 Appendix B1, Part 4: a fourth lag, on the firm-years with R&D for t to t-4
*     bootstrap: Section 7.3
*------------------------------------------------------------------------------
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 rd_l3 rdsq_l3 $controls i.year if s_lag4, fe vce(cluster firm_id)
lincom rd + rd_l1 + rd_l2 + rd_l3
lincom rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3
test rd_l3 rdsq_l3
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 rd_l3 rdsq_l3 rd_l4 rdsq_l4 $controls i.year if s_lag4, fe vce(cluster firm_id)
lincom rd + rd_l1 + rd_l2 + rd_l3 + rd_l4
lincom rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3 + rdsq_l4
test rd_l4 rdsq_l4


*------------------------------------------------------------------------------
* 3.9 Table 2, row "Without ROA" (and Appendix E1, Part 3)
*------------------------------------------------------------------------------
xtreg tobinq rd rd_sq size_eur cash_holdings i.year if reg_samp, fe vce(cluster firm_id)
nlcom -_b[rd] / (2 * _b[rd_sq])
reg tobinq rd rd_sq size_eur cash_holdings i.year if reg_samp, vce(cluster firm_id)
xtreg tobinq rd rd_sq size_eur cash_holdings i.year if s_common, fe vce(cluster firm_id)
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 size_eur cash_holdings i.year if s_common, fe vce(cluster firm_id)
lincom rd_sq + rdsq_l1
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 size_eur cash_holdings i.year if s_common, fe vce(cluster firm_id)
lincom rd_sq + rdsq_l1 + rdsq_l2
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 rd_l3 rdsq_l3 size_eur cash_holdings i.year if s_common, fe vce(cluster firm_id)
lincom rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3
summarize rd if s_common, detail
local c50 = 2 * r(p50)
local c95 = 2 * r(p95)
lincom rd + rd_l1 + rd_l2 + rd_l3 + `c50'*rd_sq + `c50'*rdsq_l1 + `c50'*rdsq_l2 + `c50'*rdsq_l3   // slope at the median
lincom rd + rd_l1 + rd_l2 + rd_l3 + `c95'*rd_sq + `c95'*rdsq_l1 + `c95'*rdsq_l2 + `c95'*rdsq_l3   // slope at the 95th percentile


*------------------------------------------------------------------------------
* 3.10 Appendix B2 and Figure 2, Panel C
*     Part 1: linear spline with knots at the 33rd, 67th and 90th percentile of positive R&D
*------------------------------------------------------------------------------
preserve
keep if reg_samp
_pctile rd if rd > 0, p(33.33 66.67 90)
mkspline seg1 `r(r1)' seg2 `r(r2)' seg3 `r(r3)' seg4 = rd
xtreg tobinq seg1 seg2 seg3 seg4 $controls i.year, fe vce(cluster firm_id)
lincom seg4 - seg1
* Appendix B2, Part 2: zero R&D and five bins of positive R&D
xtile quintile = rd if rd > 0, nq(5)
gen bin = cond(rd == 0, 0, quintile)
tabstat rd, by(bin) stat(min max mean n) format(%9.3f)
xtreg tobinq i.bin $controls i.year, fe vce(cluster firm_id)
lincom 5.bin - 1.bin
lincom 5.bin - 3.bin
* Figure 2, Panel C: distribution of R&D / assets in bins of 0.05
gen bin_lo = floor(rd / 0.05 + 0.0000001) * 0.05
contract bin_lo, freq(firmyears)
egen total = total(firmyears)
gen share = firmyears / total
export delimited bin_lo firmyears share using "$out/fig2_panel_c.csv", replace
restore


*------------------------------------------------------------------------------
* 3.11 Appendix B3, Panel B: firm and country-by-year fixed effects (Panel A repeats Table 2)
*     bootstrap: Section 7.4
*------------------------------------------------------------------------------
xtreg tobinq rd rd_sq $controls i.cy_id if reg_samp, fe vce(cluster firm_id)
nlcom -_b[rd] / (2 * _b[rd_sq])
test rd rd_sq
xtreg tobinq rd rd_sq $controls i.cy_id if s_common, fe vce(cluster firm_id)
test rd rd_sq
nlcom -_b[rd] / (2 * _b[rd_sq])
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 $controls i.cy_id if s_common, fe vce(cluster firm_id)
lincom rd + rd_l1
lincom rd_sq + rdsq_l1
test (rd + rd_l1 = 0) (rd_sq + rdsq_l1 = 0)
nlcom -(_b[rd] + _b[rd_l1]) / (2 * (_b[rd_sq] + _b[rdsq_l1]))
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 $controls i.cy_id if s_common, fe vce(cluster firm_id)
lincom rd + rd_l1 + rd_l2
lincom rd_sq + rdsq_l1 + rdsq_l2
test (rd + rd_l1 + rd_l2 = 0) (rd_sq + rdsq_l1 + rdsq_l2 = 0)
nlcom -(_b[rd] + _b[rd_l1] + _b[rd_l2]) / (2 * (_b[rd_sq] + _b[rdsq_l1] + _b[rdsq_l2]))
xtreg tobinq rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 rd_l3 rdsq_l3 $controls i.cy_id if s_common, fe vce(cluster firm_id)
lincom rd + rd_l1 + rd_l2 + rd_l3
lincom rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3
test (rd + rd_l1 + rd_l2 + rd_l3 = 0) (rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3 = 0)
nlcom -(_b[rd] + _b[rd_l1] + _b[rd_l2] + _b[rd_l3]) / (2 * (_b[rd_sq] + _b[rdsq_l1] + _b[rdsq_l2] + _b[rdsq_l3]))


*==============================================================================
* 4. H2: DENMARK AND BELGIUM (TABLE 3, FIGURE 3; APPENDICES C1, C2)
*==============================================================================

use "$out/analysis.dta", clear


*------------------------------------------------------------------------------
* 4.1 Table 3, columns 1 and 2, and Appendix C1, Part 1 (bootstrap: Section 7.1)
*------------------------------------------------------------------------------
reg tobinq rd rd_dk rd_be $controls if reg_samp, vce(cluster firm_id)                                // C1 (1)
test rd_dk = rd_be
reg tobinq rd rd_dk rd_be denmark belgium $controls if reg_samp, vce(cluster firm_id)                // C1 (2)
test rd_dk = rd_be
reg tobinq rd rd_dk rd_be denmark belgium $controls i.year if reg_samp, vce(cluster firm_id)         // Table 3 (1)
test rd_dk = rd_be
xtreg tobinq rd rd_dk rd_be $controls i.year if reg_samp, fe vce(cluster firm_id)                    // Table 3 (2)
test rd_dk = rd_be
test rd_dk rd_be


*------------------------------------------------------------------------------
* 4.2 Table 3, column 3: country-by-year fixed effects (bootstrap: Section 7.4)
*------------------------------------------------------------------------------
xtreg tobinq rd rd_dk rd_be $controls i.cy_id if reg_samp, fe vce(cluster firm_id)
test rd_dk = rd_be


*------------------------------------------------------------------------------
* 4.3 Table 3, column 4, and Appendix C1, Part 2: lags with their own interactions
*     The long-run terms are the sums over the lags. Bootstrap: Section 7.2
*------------------------------------------------------------------------------
xtreg tobinq rd rd_dk rd_be $controls i.year if s_common, fe vce(cluster firm_id)                    // C1 Part 2 (1)
xtreg tobinq rd rd_l1 rd_dk rddk_l1 rd_be rdbe_l1 $controls i.year if s_common, fe vce(cluster firm_id)
lincom rd + rd_l1
lincom rd_dk + rddk_l1
lincom rd_be + rdbe_l1
test rd_l1 rddk_l1 rdbe_l1
xtreg tobinq rd rd_l1 rd_l2 rd_dk rddk_l1 rddk_l2 rd_be rdbe_l1 rdbe_l2 $controls i.year if s_common, fe vce(cluster firm_id)
lincom rd + rd_l1 + rd_l2
lincom rd_dk + rddk_l1 + rddk_l2
lincom rd_be + rdbe_l1 + rdbe_l2
test rd_l1 rd_l2 rddk_l1 rddk_l2 rdbe_l1 rdbe_l2
xtreg tobinq rd rd_l1 rd_l2 rd_l3 rd_dk rddk_l1 rddk_l2 rddk_l3 rd_be rdbe_l1 rdbe_l2 rdbe_l3 $controls i.year if s_common, fe vce(cluster firm_id)   // Table 3 (4)
lincom rd + rd_l1 + rd_l2 + rd_l3
lincom rd_dk + rddk_l1 + rddk_l2 + rddk_l3
lincom rd_be + rdbe_l1 + rdbe_l2 + rdbe_l3
test rd_l1 rd_l2 rd_l3 rddk_l1 rddk_l2 rddk_l3 rdbe_l1 rdbe_l2 rdbe_l3


*------------------------------------------------------------------------------
* 4.4 Table 3, column 5: three lags with country-by-year fixed effects (bootstrap: Section 7.4)
*------------------------------------------------------------------------------
xtreg tobinq rd rd_l1 rd_l2 rd_l3 rd_dk rddk_l1 rddk_l2 rddk_l3 rd_be rdbe_l1 rdbe_l2 rdbe_l3 $controls i.cy_id if s_common, fe vce(cluster firm_id)
lincom rd + rd_l1 + rd_l2 + rd_l3
lincom rd_dk + rddk_l1 + rddk_l2 + rddk_l3
lincom rd_be + rdbe_l1 + rdbe_l2 + rdbe_l3


*------------------------------------------------------------------------------
* 4.5 Appendix C2, Part 1: quadratic country interactions
*------------------------------------------------------------------------------
gen double rdsq_dk = rd_sq * denmark
gen double rdsq_be = rd_sq * belgium
xtreg tobinq rd rd_sq rd_dk rdsq_dk rd_be rdsq_be $controls i.year if reg_samp, fe vce(cluster firm_id)
test rd_dk rdsq_dk
test rd_be rdsq_be
test rd_dk rdsq_dk rd_be rdsq_be


*------------------------------------------------------------------------------
* 4.6 Appendix C2, Part 2: drop one Danish or Belgian firm at a time
*------------------------------------------------------------------------------
levelsof firm_id if reg_samp & (denmark | belgium), local(firms)
foreach f of local firms {
    display _n "==================== without firm `f' ===================="
    reg tobinq rd rd_dk rd_be denmark belgium $controls if reg_samp & firm_id != `f', vce(cluster firm_id)
    xtreg tobinq rd rd_dk rd_be $controls i.year if reg_samp & firm_id != `f', fe vce(cluster firm_id)
}


*------------------------------------------------------------------------------
* 4.7 Appendix C2, Part 3, and Figure 3: mean Q in eight sets of R&D
*     zero, the four lowest quintiles of positive R&D, and the top quintile split at 0.5 and 0.75
*------------------------------------------------------------------------------
preserve
keep if reg_samp
xtile quintile = rd if rd > 0, nq(5)
gen set = cond(rd == 0, 0, cond(quintile < 5, quintile, cond(rd < 0.5, 5, cond(rd < 0.75, 6, 7))))
tab set country_group, summarize(tobinq) means freq
collapse (mean) mean_q = tobinq (count) firmyears = tobinq, by(country_group set)
export delimited using "$out/fig3_group_means.csv", replace
restore


*------------------------------------------------------------------------------
* 4.8 Appendix C2, Part 4: mean Tobin's Q and R&D intensity by country (figure)
*------------------------------------------------------------------------------
preserve
keep if reg_samp
collapse (mean) mean_q = tobinq mean_rd = rd (median) median_q = tobinq (count) firmyears = tobinq, by(fic)
gsort -firmyears
list, noobs
export delimited using "$out/fig_c2_country.csv", replace
restore


*==============================================================================
* 5. H3: MARKET CONCENTRATION (TABLE 4, FIGURE 4; APPENDIX D1)
*==============================================================================

use "$out/analysis.dta", clear


*------------------------------------------------------------------------------
* 5.1 Table 4, columns 1 and 2, and Appendix D1, Part 1
*------------------------------------------------------------------------------
reg tobinq rd hhi_sales rd_hhi $controls if reg_samp, vce(cluster firm_id)                      // D1 (1)
reg tobinq rd hhi_sales rd_hhi $controls i.year if reg_samp, vce(cluster firm_id)               // Table 4 (1)
xtreg tobinq rd hhi_sales rd_hhi $controls i.year if reg_samp, fe vce(cluster firm_id)          // Table 4 (2)
lincom rd + 0.3 * rd_hhi
lincom rd + 0.6 * rd_hhi
lincom rd + 0.9 * rd_hhi
xtreg tobinq rd hhi_sales rd_hhi $controls i.year if reg_samp ///
    & !(fic == "BEL" & inlist(year, 2012, 2013)) & !(fic == "DNK" & year == 2015), fe vce(cluster firm_id)   // D1 (4)
xtreg tobinq rd hhi_sales rd_hhi $controls i.year if reg_samp & n_firms >= 5, fe vce(cluster firm_id)          // D1 (5)


*------------------------------------------------------------------------------
* 5.2 Table 4: the country-cluster p-values
*------------------------------------------------------------------------------
xtreg tobinq rd hhi_sales rd_hhi $controls i.year if reg_samp, fe vce(cluster country_id)


*------------------------------------------------------------------------------
* 5.3 Table 4, column 3: country-by-year fixed effects (they absorb the HHI level)
*------------------------------------------------------------------------------
xtreg tobinq rd rd_hhi $controls i.cy_id if reg_samp, fe vce(cluster firm_id)
lincom rd + 0.3 * rd_hhi
lincom rd + 0.6 * rd_hhi
lincom rd + 0.9 * rd_hhi
xtreg tobinq rd rd_hhi $controls i.cy_id if reg_samp, fe vce(cluster country_id)


*------------------------------------------------------------------------------
* 5.4 Table 4, column 4, and Appendix D1, Part 2: lags, each times the HHI of year t
*------------------------------------------------------------------------------
xtreg tobinq rd hhi_sales rd_hhi $controls i.year if s_common, fe vce(cluster firm_id)          // D1 Part 2 (1)
xtreg tobinq rd rd_l1 hhi_sales rd_hhi rdhhi_l1 $controls i.year if s_common, fe vce(cluster firm_id)
lincom rd + rd_l1
lincom rd_hhi + rdhhi_l1
test rd_l1 rdhhi_l1
xtreg tobinq rd rd_l1 rd_l2 hhi_sales rd_hhi rdhhi_l1 rdhhi_l2 $controls i.year if s_common, fe vce(cluster firm_id)
lincom rd + rd_l1 + rd_l2
lincom rd_hhi + rdhhi_l1 + rdhhi_l2
test rd_l1 rd_l2 rdhhi_l1 rdhhi_l2
xtreg tobinq rd rd_l1 rd_l2 rd_l3 hhi_sales rd_hhi rdhhi_l1 rdhhi_l2 rdhhi_l3 $controls i.year if s_common, fe vce(cluster firm_id)   // Table 4 (4)
lincom rd + rd_l1 + rd_l2 + rd_l3
lincom rd_hhi + rdhhi_l1 + rdhhi_l2 + rdhhi_l3
test rd_l1 rd_l2 rd_l3 rdhhi_l1 rdhhi_l2 rdhhi_l3
foreach h in 0.3 0.6 0.9 {
    lincom rd + rd_l1 + rd_l2 + rd_l3 + `h'*rd_hhi + `h'*rdhhi_l1 + `h'*rdhhi_l2 + `h'*rdhhi_l3
}
xtreg tobinq rd rd_l1 rd_l2 rd_l3 hhi_sales rd_hhi rdhhi_l1 rdhhi_l2 rdhhi_l3 $controls i.year if s_common, fe vce(cluster country_id)
lincom rd_hhi + rdhhi_l1 + rdhhi_l2 + rdhhi_l3


*------------------------------------------------------------------------------
* 5.5 Table 4, column 5: three lags with country-by-year fixed effects
*------------------------------------------------------------------------------
xtreg tobinq rd rd_l1 rd_l2 rd_l3 rd_hhi rdhhi_l1 rdhhi_l2 rdhhi_l3 $controls i.cy_id if s_common, fe vce(cluster firm_id)
lincom rd_hhi + rdhhi_l1 + rdhhi_l2 + rdhhi_l3
foreach h in 0.3 0.6 0.9 {
    lincom rd + rd_l1 + rd_l2 + rd_l3 + `h'*rd_hhi + `h'*rdhhi_l1 + `h'*rdhhi_l2 + `h'*rdhhi_l3
}
xtreg tobinq rd rd_l1 rd_l2 rd_l3 rd_hhi rdhhi_l1 rdhhi_l2 rdhhi_l3 $controls i.cy_id if s_common, fe vce(cluster country_id)
lincom rd_hhi + rdhhi_l1 + rdhhi_l2 + rdhhi_l3


*------------------------------------------------------------------------------
* 5.6 Table 4, Panel B, and Appendix D1, Parts 4 and 5: the four other HHIs
*------------------------------------------------------------------------------
foreach h in mv at tg emp {
    display _n "==================== HHI of `h' ===================="
    reg   tobinq rd hhi_`h' rd_`h' $controls i.year if reg_samp, vce(cluster firm_id)                 // pooled
    xtreg tobinq rd hhi_`h' rd_`h' $controls i.year if reg_samp, fe vce(cluster firm_id)              // firm FE
    foreach v in 0.3 0.6 0.9 {
        lincom rd + `v' * rd_`h'
    }
    xtreg tobinq rd rd_`h' $controls i.cy_id if reg_samp, fe vce(cluster firm_id)                    // country-by-year
    xtreg tobinq rd hhi_`h' rd_`h' $controls i.year if s_common, fe vce(cluster firm_id)              // no lags
    foreach v in 0.3 0.6 0.9 {
        lincom rd + `v' * rd_`h'
    }
    xtreg tobinq rd rd_l1 hhi_`h' rd_`h' rd`h'_l1 $controls i.year if s_common, fe vce(cluster firm_id)
    lincom rd_`h' + rd`h'_l1
    foreach v in 0.3 0.6 0.9 {
        lincom rd + rd_l1 + `v'*rd_`h' + `v'*rd`h'_l1
    }
    xtreg tobinq rd rd_l1 rd_l2 hhi_`h' rd_`h' rd`h'_l1 rd`h'_l2 $controls i.year if s_common, fe vce(cluster firm_id)
    lincom rd_`h' + rd`h'_l1 + rd`h'_l2
    foreach v in 0.3 0.6 0.9 {
        lincom rd + rd_l1 + rd_l2 + `v'*rd_`h' + `v'*rd`h'_l1 + `v'*rd`h'_l2
    }
    xtreg tobinq rd rd_l1 rd_l2 rd_l3 hhi_`h' rd_`h' rd`h'_l1 rd`h'_l2 rd`h'_l3 $controls i.year if s_common, fe vce(cluster firm_id)
    lincom rd_`h' + rd`h'_l1 + rd`h'_l2 + rd`h'_l3
    foreach v in 0.3 0.6 0.9 {
        lincom rd + rd_l1 + rd_l2 + rd_l3 + `v'*rd_`h' + `v'*rd`h'_l1 + `v'*rd`h'_l2 + `v'*rd`h'_l3
    }
    xtreg tobinq rd rd_l1 rd_l2 rd_l3 rd_`h' rd`h'_l1 rd`h'_l2 rd`h'_l3 $controls i.cy_id if s_common, fe vce(cluster firm_id)
    lincom rd_`h' + rd`h'_l1 + rd`h'_l2 + rd`h'_l3
}


*------------------------------------------------------------------------------
* 5.7 Appendix D1, Part 3: does R&D drive concentration? Country-year panel, clustered by country
*------------------------------------------------------------------------------
preserve
keep if reg_samp
gen double rd_x_assets = rd * at_eur
collapse (mean) hhi = hhi_sales firms = n_firms rd_mean = rd (sum) rd_x_assets assets = at_eur, by(country_id year)
gen double rd_weighted = rd_x_assets / assets
xtset country_id year
areg hhi L.rd_mean firms i.year, absorb(country_id) vce(cluster country_id)                   // (1)
areg hhi L.rd_weighted firms i.year, absorb(country_id) vce(cluster country_id)               // (2)
areg hhi rd_mean firms i.year, absorb(country_id) vce(cluster country_id)                     // (3)
areg hhi L.rd_mean firms i.year if firms >= 5, absorb(country_id) vce(cluster country_id)     // (4)
restore


*------------------------------------------------------------------------------
* 5.8 Figure 4: effect of R&D at an HHI of 0.3, 0.6 and 0.9 (Appendix D1, Part 5)
*------------------------------------------------------------------------------

use "$out/analysis.dta", clear
* copies of the HHI-of-sales interactions under the same names as the other HHIs
gen double rd_sales = rd_hhi
forvalues j = 1/3 {
    gen double rdsales_l`j' = rdhhi_l`j'
}
postfile fig str5 measure col hhi b se share using "$out/fig4_effects.dta", replace
quietly {
    foreach h in sales mv at tg emp {
        * share of firm-years with an HHI of 0.9 or more
        gen byte high = hhi_`h' >= 0.9 if !missing(hhi_`h')
        summarize high if reg_samp
        local share = r(mean)
        drop high
        * column 2: all firm-years
        xtreg tobinq rd hhi_`h' rd_`h' $controls i.year if reg_samp, fe vce(cluster firm_id)
        foreach v in 0.3 0.6 0.9 {
            lincom rd + `v' * rd_`h'
            post fig ("`h'") (2) (`v') (r(estimate)) (r(se)) (`share')
        }
        * columns 3 to 6: no lags to three lags on the common sample
        xtreg tobinq rd hhi_`h' rd_`h' $controls i.year if s_common, fe vce(cluster firm_id)
        foreach v in 0.3 0.6 0.9 {
            lincom rd + `v' * rd_`h'
            post fig ("`h'") (3) (`v') (r(estimate)) (r(se)) (`share')
        }
        xtreg tobinq rd rd_l1 hhi_`h' rd_`h' rd`h'_l1 $controls i.year if s_common, fe vce(cluster firm_id)
        foreach v in 0.3 0.6 0.9 {
            lincom rd + rd_l1 + `v'*rd_`h' + `v'*rd`h'_l1
            post fig ("`h'") (4) (`v') (r(estimate)) (r(se)) (`share')
        }
        xtreg tobinq rd rd_l1 rd_l2 hhi_`h' rd_`h' rd`h'_l1 rd`h'_l2 $controls i.year if s_common, fe vce(cluster firm_id)
        foreach v in 0.3 0.6 0.9 {
            lincom rd + rd_l1 + rd_l2 + `v'*rd_`h' + `v'*rd`h'_l1 + `v'*rd`h'_l2
            post fig ("`h'") (5) (`v') (r(estimate)) (r(se)) (`share')
        }
        xtreg tobinq rd rd_l1 rd_l2 rd_l3 hhi_`h' rd_`h' rd`h'_l1 rd`h'_l2 rd`h'_l3 $controls i.year if s_common, fe vce(cluster firm_id)
        foreach v in 0.3 0.6 0.9 {
            lincom rd + rd_l1 + rd_l2 + rd_l3 + `v'*rd_`h' + `v'*rd`h'_l1 + `v'*rd`h'_l2 + `v'*rd`h'_l3
            post fig ("`h'") (6) (`v') (r(estimate)) (r(se)) (`share')
        }
    }
}
postclose fig
use "$out/fig4_effects.dta", clear
export delimited using "$out/fig4_effects.csv", replace


*==============================================================================
* 6. ROBUSTNESS (APPENDICES E1, E2, E3)
*==============================================================================
* For each check: H1 (squared term, turning point), H2 (the two interactions and their equality)
* and H3 (R&D x HHI), with firm and year fixed effects.

use "$out/analysis.dta", clear


*------------------------------------------------------------------------------
* 6.1 Appendix E1, Parts 1 and 2: double-selection lasso among twelve candidate controls
*     every variable is first purged of firm and year effects
*------------------------------------------------------------------------------
local candidates "size_eur roa cash_holdings leverage sales_growth tangibility intangibles_ratio log_emp dividend_payer sga_intensity gross_margin capex_intensity"
gen byte s_lasso = reg_samp & !missing(tobinq, rd, size_eur, roa, cash_holdings, leverage, sales_growth, ///
    tangibility, intangibles_ratio, log_emp, dividend_payer, sga_intensity, gross_margin, capex_intensity)
local purged ""
foreach v in tobinq rd rd_sq `candidates' {
    xtreg `v' i.year if s_lasso, fe
    predict double p_`v' if s_lasso, e
    if !inlist("`v'", "tobinq", "rd", "rd_sq") local purged `purged' p_`v'
}
dsregress p_tobinq p_rd p_rd_sq, controls(`purged') vce(cluster firm_id) rseed($seed)
test p_rd p_rd_sq
nlcom -_b[p_rd] / (2 * _b[p_rd_sq])
lassocoef (., for(p_tobinq)) (., for(p_rd)) (., for(p_rd_sq))


*------------------------------------------------------------------------------
* 6.2 Appendix E1, Part 3: added controls, each next to the baseline on the same sample
*------------------------------------------------------------------------------
foreach x in tangibility capex_intensity leverage sales_growth "capex_intensity leverage sales_growth tangibility" {
    display _n "==================== controls added: `x' ===================="
    local same ""
    foreach v of local x {
        local same "`same' & !missing(`v')"
    }
    foreach added in "" "`x'" {
        xtreg tobinq rd rd_sq $controls `added' i.year if reg_samp `same', fe vce(cluster firm_id)
        nlcom -_b[rd] / (2 * _b[rd_sq])
        xtreg tobinq rd rd_dk rd_be $controls `added' i.year if reg_samp `same', fe vce(cluster firm_id)
        test rd_dk = rd_be
        xtreg tobinq rd hhi_sales rd_hhi $controls `added' i.year if reg_samp `same', fe vce(cluster firm_id)
    }
}
* ROA left out
xtreg tobinq rd rd_dk rd_be size_eur cash_holdings i.year if reg_samp, fe vce(cluster firm_id)
test rd_dk = rd_be
xtreg tobinq rd hhi_sales rd_hhi size_eur cash_holdings i.year if reg_samp, fe vce(cluster firm_id)
* R&D x size, with size centred at its mean
summarize size_eur if reg_samp
gen double rd_size   = rd * (size_eur - r(mean))
gen double rdsq_size = rd_sq * (size_eur - r(mean))
xtreg tobinq rd rd_sq rd_size $controls i.year if reg_samp, fe vce(cluster firm_id)
nlcom -_b[rd] / (2 * _b[rd_sq])
xtreg tobinq rd rd_dk rd_be rd_size $controls i.year if reg_samp, fe vce(cluster firm_id)
test rd_dk = rd_be
xtreg tobinq rd hhi_sales rd_hhi rd_size $controls i.year if reg_samp, fe vce(cluster firm_id)
xtreg tobinq rd rd_sq rd_size rdsq_size $controls i.year if reg_samp, fe vce(cluster firm_id)
test rd_size rdsq_size


*------------------------------------------------------------------------------
* 6.3 Appendix E2: other share prices (same listing)
*     three months after the fiscal year-end, and the average and median of the twelve
*     monthly prices up to the year-end (at least six prices)
*------------------------------------------------------------------------------
use "Securitydaily.dta", clear
merge m:1 gvkey using "$out/gvkeys.dta", keep(match) nogen
keep if tpci == "0" & !missing(prccm)
gen month = mofd(datadate)
keep gvkey iid month prccm
duplicates drop gvkey iid month prccm, force
bysort gvkey iid month: keep if _n == _N
save "$out/monthly_prices.dta", replace

use "$out/analysis.dta", clear
keep gvkey iid year datadate
gen month = mofd(datadate) + 3
merge m:1 gvkey iid month using "$out/monthly_prices.dta", keep(master match) keepusing(prccm) nogen
rename prccm price_3m
forvalues j = 0/11 {
    replace month = mofd(datadate) - `j'
    merge m:1 gvkey iid month using "$out/monthly_prices.dta", keep(master match) keepusing(prccm) nogen
    rename prccm price_m`j'
}
egen n_prices     = rownonmiss(price_m0-price_m11)
egen price_avg12  = rowmean(price_m0-price_m11)
egen price_med12  = rowmedian(price_m0-price_m11)
replace price_avg12 = . if n_prices < 6
replace price_med12 = . if n_prices < 6
keep gvkey year price_3m price_avg12 price_med12
save "$out/other_prices.dta", replace

use "$out/analysis.dta", clear
merge 1:1 gvkey year using "$out/other_prices.dta", nogen
foreach p in 3m avg12 med12 {
    gen double q_`p' = (price_`p' * px_fx * cshoi + dt) / at
    winsor2 q_`p', cuts(1 99) replace
}
* each pair: the baseline Q on the same firm-years, then the other Q
foreach y in "tobinq q_3m" "tobinq q_avg12 q_med12" {
    local same : word 2 of `y'
    foreach q of local y {
        display _n "==================== outcome `q' on the firm-years with `same' ===================="
        xtreg `q' rd rd_sq $controls i.year if reg_samp & !missing(`same'), fe vce(cluster firm_id)
        nlcom -_b[rd] / (2 * _b[rd_sq])
        xtreg `q' rd rd_dk rd_be $controls i.year if reg_samp & !missing(`same'), fe vce(cluster firm_id)
        test rd_dk = rd_be
        xtreg `q' rd hhi_sales rd_hhi $controls i.year if reg_samp & !missing(`same'), fe vce(cluster firm_id)
    }
}


*------------------------------------------------------------------------------
* 6.4 Appendix E2: the other checks
*------------------------------------------------------------------------------
use "$out/analysis.dta", clear
* the ten largest firms by mean total assets in euros
bysort firm_id: egen double mean_assets = mean(cond(reg_samp, at_eur, .))
egen byte first_firm = tag(firm_id) if reg_samp
egen size_rank = rank(-mean_assets) if first_firm, unique
bysort firm_id: egen rank = max(size_rank)

* checks that only change the sample: missing R&D dropped, without the ten largest firms,
* 2010 to 2017, 2018 to 2025, and the firm-years with a market-to-book ratio
foreach s in "!xrd_miss" "rank > 10" "year <= 2017" "year >= 2018" "!missing(mtb_pos)" {
    display _n "==================== sample: `s' ===================="
    xtreg tobinq rd rd_sq $controls i.year if reg_samp & `s', fe vce(cluster firm_id)
    nlcom -_b[rd] / (2 * _b[rd_sq])
    xtreg tobinq rd rd_dk rd_be $controls i.year if reg_samp & `s', fe vce(cluster firm_id)
    test rd_dk = rd_be
    xtreg tobinq rd hhi_sales rd_hhi $controls i.year if reg_samp & `s', fe vce(cluster firm_id)
}

* indicator for missing R&D
xtreg tobinq rd rd_sq xrd_miss $controls i.year if reg_samp, fe vce(cluster firm_id)
nlcom -_b[rd] / (2 * _b[rd_sq])
xtreg tobinq rd rd_dk rd_be xrd_miss $controls i.year if reg_samp, fe vce(cluster firm_id)
test rd_dk = rd_be
xtreg tobinq rd hhi_sales rd_hhi xrd_miss $controls i.year if reg_samp, fe vce(cluster firm_id)

* market-to-book as the outcome
xtreg mtb_pos rd rd_sq $controls i.year if reg_samp, fe vce(cluster firm_id)
nlcom -_b[rd] / (2 * _b[rd_sq])
xtreg mtb_pos rd rd_dk rd_be $controls i.year if reg_samp, fe vce(cluster firm_id)
test rd_dk = rd_be
xtreg mtb_pos rd hhi_sales rd_hhi $controls i.year if reg_samp, fe vce(cluster firm_id)

* no winsorising, and the further checks named in the notes: other winsorising levels, missing R&D
* filled with the group median or 75th percentile of the reporters, ln(Q) and R&D / sales.
* Each check replaces Q, R&D or ROA and cash holdings; x is R&D in the check.
winsor2 tobinq_raw rd_intensity_assets_raw roa_raw cash_holdings_raw, cuts(5 95) suffix(_w5)
winsor2 tobinq_raw rd_intensity_assets_raw roa_raw cash_holdings_raw, cuts(2.5 97.5) suffix(_w25)
winsor2 tobinq_raw rd_intensity_assets_raw roa_raw cash_holdings_raw, cuts(0.5 99.5) suffix(_w05)
gen double rd_median = rd
gen double rd_p75 = rd
foreach g in "Denmark" "Belgium" "Rest of the EU27" {
    summarize rd if reg_samp & !xrd_miss & country_group == "`g'", detail
    replace rd_median = r(p50) if xrd_miss & country_group == "`g'"
    replace rd_p75    = r(p75) if xrd_miss & country_group == "`g'"
}
gen double ln_q = ln(tobinq)
foreach c in "tobinq_raw rd_intensity_assets_raw roa_raw cash_holdings_raw" ///
             "tobinq_raw_w5 rd_intensity_assets_raw_w5 roa_raw_w5 cash_holdings_raw_w5" ///
             "tobinq_raw_w25 rd_intensity_assets_raw_w25 roa_raw_w25 cash_holdings_raw_w25" ///
             "tobinq_raw_w05 rd_intensity_assets_raw_w05 roa_raw_w05 cash_holdings_raw_w05" ///
             "tobinq rd_median roa cash_holdings" "tobinq rd_p75 roa cash_holdings" ///
             "ln_q rd roa cash_holdings" "tobinq rd_intensity_sales roa cash_holdings" {
    tokenize `c'
    display _n "==================== outcome `1', R&D `2', controls size_eur `3' `4' ===================="
    capture drop x x_sq x_dk x_be x_hhi
    gen double x     = `2'
    gen double x_sq  = x^2
    gen double x_dk  = x * denmark
    gen double x_be  = x * belgium
    gen double x_hhi = x * hhi_sales
    xtreg `1' x x_sq size_eur `3' `4' i.year if reg_samp & !missing(x), fe vce(cluster firm_id)
    nlcom -_b[x] / (2 * _b[x_sq])
    xtreg `1' x x_dk x_be size_eur `3' `4' i.year if reg_samp & !missing(x), fe vce(cluster firm_id)
    test x_dk = x_be
    xtreg `1' x hhi_sales x_hhi size_eur `3' `4' i.year if reg_samp & !missing(x), fe vce(cluster firm_id)
}
* R&D / sales: the baseline on the same firm-years
xtreg tobinq rd rd_sq $controls i.year if reg_samp & !missing(rd_intensity_sales), fe vce(cluster firm_id)

* the firms marked in Appendix A4: three firms (narrow) and 30 more (wide) whose names do not look
* like life science
gen byte narrow = 0
foreach n in "ONTEX" "SOLAR FOODS" "SOPHARMA TRADING" {
    replace narrow = 1 if strpos(upper(conm), "`n'")
}
gen byte wide = narrow
foreach n in "DELTA PLUS" "OLMIX" "LUMIBIRD" "FERMENTALG" "2INVEST" "AUREUM REALWERT" "NOVEMBER AG" ///
    "MPH HEALTH CARE" "CANNOVUM" "BMP PHARMA TRADING" "NATURLAND HOLDING" "NUTEX INVESTMENTS" "GLANBIA" ///
    "BIOERA" "ENERVIT" "EL. EN. SPA" "GRUPA MODNE ZAKUPY" "PRIVATE RENTED SECTOR" "HARPER HYGIENICS" ///
    "LUBAWA" "SCANDINAVIAN REAL" "NIDHOGG RESOURCES" "LN FUTURE INVEST" "UNWRAP FINANCE" "KDVENTURES" ///
    "SEMCON" "HEMPLY BALANCE" "NICOCCINO" "HANDICARE" {
    replace wide = 1 if strpos(upper(conm), "`n'")
}
replace wide = 1 if strtrim(upper(conm)) == "PCAS"
* dropping only Novo Nordisk, or the two largest Danish firms
gen byte novo = strpos(upper(conm), "NOVO NORDISK") > 0
egen dk_rank = rank(-mean_assets) if first_firm & denmark, unique
bysort firm_id: egen rank_dk = max(dk_rank)
foreach s in "!narrow" "!wide" "!novo" "!(denmark & rank_dk <= 2)" {
    display _n "==================== sample: `s' ===================="
    xtreg tobinq rd rd_sq $controls i.year if reg_samp & `s', fe vce(cluster firm_id)
    nlcom -_b[rd] / (2 * _b[rd_sq])
    xtreg tobinq rd rd_dk rd_be $controls i.year if reg_samp & `s', fe vce(cluster firm_id)
    test rd_dk = rd_be
    xtreg tobinq rd hhi_sales rd_hhi $controls i.year if reg_samp & `s', fe vce(cluster firm_id)
}


*------------------------------------------------------------------------------
* 6.5 Appendix E3: R&D relative to tangible assets, in the six columns of Table 2
*     bootstrap: Sections 7.1 and 7.2
*------------------------------------------------------------------------------
use "$out/analysis.dta", clear
gen double rt = rd_intensity_tang
gen double rt_sq = rt^2
gen double rt_dk = rt * denmark
gen double rt_be = rt * belgium
gen double rt_hhi = rt * hhi_sales
forvalues j = 1/3 {
    gen double rt_l`j'    = L`j'.rt
    gen double rtsq_l`j'  = rt_l`j'^2
    gen double rtdk_l`j'  = rt_l`j' * denmark
    gen double rtbe_l`j'  = rt_l`j' * belgium
    gen double rthhi_l`j' = rt_l`j' * hhi_sales
}
gen byte s_tang   = reg_samp & !missing(rt)
gen byte s_tang_c = s_tang & !missing(rt_l1, rt_l2, rt_l3)
save "$out/analysis_tangible.dta", replace

* Part 1 (H1)
reg tobinq rt rt_sq $controls i.year if s_tang, vce(cluster firm_id)
xtreg tobinq rt rt_sq $controls i.year if s_tang, fe vce(cluster firm_id)
nlcom -_b[rt] / (2 * _b[rt_sq])
xtreg tobinq rt rt_sq $controls i.year if s_tang_c, fe vce(cluster firm_id)
nlcom -_b[rt] / (2 * _b[rt_sq])
xtreg tobinq rt rt_sq rt_l1 rtsq_l1 $controls i.year if s_tang_c, fe vce(cluster firm_id)
lincom rt + rt_l1
lincom rt_sq + rtsq_l1
nlcom -(_b[rt] + _b[rt_l1]) / (2 * (_b[rt_sq] + _b[rtsq_l1]))
xtreg tobinq rt rt_sq rt_l1 rtsq_l1 rt_l2 rtsq_l2 $controls i.year if s_tang_c, fe vce(cluster firm_id)
lincom rt + rt_l1 + rt_l2
lincom rt_sq + rtsq_l1 + rtsq_l2
nlcom -(_b[rt] + _b[rt_l1] + _b[rt_l2]) / (2 * (_b[rt_sq] + _b[rtsq_l1] + _b[rtsq_l2]))
xtreg tobinq rt rt_sq rt_l1 rtsq_l1 rt_l2 rtsq_l2 rt_l3 rtsq_l3 $controls i.year if s_tang_c, fe vce(cluster firm_id)
lincom rt + rt_l1 + rt_l2 + rt_l3
lincom rt_sq + rtsq_l1 + rtsq_l2 + rtsq_l3
nlcom -(_b[rt] + _b[rt_l1] + _b[rt_l2] + _b[rt_l3]) / (2 * (_b[rt_sq] + _b[rtsq_l1] + _b[rtsq_l2] + _b[rtsq_l3]))

* Part 2 (H2)
reg tobinq rt rt_dk rt_be denmark belgium $controls i.year if s_tang, vce(cluster firm_id)
xtreg tobinq rt rt_dk rt_be $controls i.year if s_tang, fe vce(cluster firm_id)
xtreg tobinq rt rt_dk rt_be $controls i.year if s_tang_c, fe vce(cluster firm_id)
xtreg tobinq rt rt_l1 rt_dk rtdk_l1 rt_be rtbe_l1 $controls i.year if s_tang_c, fe vce(cluster firm_id)
lincom rt + rt_l1
lincom rt_dk + rtdk_l1
lincom rt_be + rtbe_l1
xtreg tobinq rt rt_l1 rt_l2 rt_dk rtdk_l1 rtdk_l2 rt_be rtbe_l1 rtbe_l2 $controls i.year if s_tang_c, fe vce(cluster firm_id)
lincom rt + rt_l1 + rt_l2
lincom rt_dk + rtdk_l1 + rtdk_l2
lincom rt_be + rtbe_l1 + rtbe_l2
xtreg tobinq rt rt_l1 rt_l2 rt_l3 rt_dk rtdk_l1 rtdk_l2 rtdk_l3 rt_be rtbe_l1 rtbe_l2 rtbe_l3 $controls i.year if s_tang_c, fe vce(cluster firm_id)
lincom rt + rt_l1 + rt_l2 + rt_l3
lincom rt_dk + rtdk_l1 + rtdk_l2 + rtdk_l3
lincom rt_be + rtbe_l1 + rtbe_l2 + rtbe_l3

* Part 3 (H3), Panel A: HHI of sales
reg tobinq rt hhi_sales rt_hhi $controls i.year if s_tang, vce(cluster firm_id)
xtreg tobinq rt hhi_sales rt_hhi $controls i.year if s_tang, fe vce(cluster firm_id)
foreach v in 0.3 0.6 0.9 {
    lincom rt + `v' * rt_hhi
}
xtreg tobinq rt hhi_sales rt_hhi $controls i.year if s_tang_c, fe vce(cluster firm_id)
xtreg tobinq rt rt_l1 hhi_sales rt_hhi rthhi_l1 $controls i.year if s_tang_c, fe vce(cluster firm_id)
lincom rt_hhi + rthhi_l1
xtreg tobinq rt rt_l1 rt_l2 hhi_sales rt_hhi rthhi_l1 rthhi_l2 $controls i.year if s_tang_c, fe vce(cluster firm_id)
lincom rt_hhi + rthhi_l1 + rthhi_l2
xtreg tobinq rt rt_l1 rt_l2 rt_l3 hhi_sales rt_hhi rthhi_l1 rthhi_l2 rthhi_l3 $controls i.year if s_tang_c, fe vce(cluster firm_id)
lincom rt_hhi + rthhi_l1 + rthhi_l2 + rthhi_l3

* Part 3, Panel B: the four other HHIs
foreach h in mv at tg emp {
    display _n "==================== R&D / tangible assets x HHI of `h' ===================="
    gen double rtx    = rt * hhi_`h'
    gen double rtx_l1 = rt_l1 * hhi_`h'
    gen double rtx_l2 = rt_l2 * hhi_`h'
    gen double rtx_l3 = rt_l3 * hhi_`h'
    reg   tobinq rt hhi_`h' rtx $controls i.year if s_tang, vce(cluster firm_id)
    xtreg tobinq rt hhi_`h' rtx $controls i.year if s_tang, fe vce(cluster firm_id)
    xtreg tobinq rt hhi_`h' rtx $controls i.year if s_tang_c, fe vce(cluster firm_id)
    xtreg tobinq rt rt_l1 hhi_`h' rtx rtx_l1 $controls i.year if s_tang_c, fe vce(cluster firm_id)
    lincom rtx + rtx_l1
    xtreg tobinq rt rt_l1 rt_l2 hhi_`h' rtx rtx_l1 rtx_l2 $controls i.year if s_tang_c, fe vce(cluster firm_id)
    lincom rtx + rtx_l1 + rtx_l2
    xtreg tobinq rt rt_l1 rt_l2 rt_l3 hhi_`h' rtx rtx_l1 rtx_l2 rtx_l3 $controls i.year if s_tang_c, fe vce(cluster firm_id)
    lincom rtx + rtx_l1 + rtx_l2 + rtx_l3
    drop rtx rtx_l1 rtx_l2 rtx_l3
}


*==============================================================================
* 7. CLUSTER BOOTSTRAP (TABLES 2, 3; APPENDICES B1, B3, C1, E3)
*==============================================================================
* Firms are drawn with replacement and keep all their years. Each draw re-estimates the models,
* with the firm effects absorbed by areg (a firm drawn twice gets two firm effects), and saves every
* number it needs as one row (draw, stat, b, se). The p-values are computed at the end from the
* saved draws and the original models:
*   one coefficient:  share of draws with |(b* - b) / se*| >= |b / se|   (bootstrap-t)
*   a joint test:     share of draws whose F for "coefficients = original estimates" is at least
*                     the original F
*   turning point:    2.5th and 97.5th percentiles of the draws
* All p-values are (count + 1) / (reps + 1). The seeds are those of the paper.

*------------------------------------------------------------------------------
* 7.1 All firm-years: Table 2 column 2, Table 3 columns 1 and 2, Appendix B1, Appendix C1
*     (run twice: R&D / total assets, then R&D / tangible assets for Appendix E3)
*------------------------------------------------------------------------------
foreach m in assets tangible {
    if "`m'" == "assets" {
        use "$out/analysis.dta", clear
        keep if reg_samp
        gen double r = rd
        local seed = $seed
    }
    else {
        use "$out/analysis_tangible.dta", clear
        keep if s_tang
        gen double r = rt
        local seed = $seed + 15
    }
    gen double r2  = r^2
    gen double rdk = r * denmark
    gen double rbe = r * belgium
    summarize r
    local rmax = r(max)
    keep firm_id year tobinq r r2 rdk rbe denmark belgium $controls
    xtset, clear
    sort firm_id year
    save "$out/boot_data.dta", replace

    * original models
    areg tobinq r r2 $controls i.year, absorb(firm_id) vce(cluster firm_id)
    estimates store h1
    local r_0  = _b[r]                 // the original coefficients, to centre the tests in the draws
    local r2_0 = _b[r2]
    areg tobinq r rdk rbe $controls i.year, absorb(firm_id) vce(cluster firm_id)
    estimates store h2
    local rdk_0 = _b[rdk]
    local rbe_0 = _b[rbe]
    reg tobinq r rdk rbe denmark belgium $controls i.year, vce(cluster firm_id)
    estimates store pooled

    * the draws
    postfile draws draw str10 stat b se using "$out/draws_`m'.dta", replace
    set seed `seed'
    quietly {
        forvalues i = 1/$reps {
            use "$out/boot_data.dta", clear
            bsample, cluster(firm_id) idcluster(newid)

            areg tobinq r r2 $controls i.year, absorb(newid) vce(cluster newid)
            post draws (`i') ("r")  (_b[r])  (_se[r])
            post draws (`i') ("r2") (_b[r2]) (_se[r2])
            test (r = `r_0') (r2 = `r2_0')
            post draws (`i') ("h1_F") (r(F)) (.)

            areg tobinq r rdk rbe $controls i.year, absorb(newid) vce(cluster newid)
            post draws (`i') ("rdk") (_b[rdk]) (_se[rdk])
            post draws (`i') ("rbe") (_b[rbe]) (_se[rbe])
            lincom rdk - rbe
            post draws (`i') ("dk_be") (r(estimate)) (r(se))
            test (rdk = `rdk_0') (rbe = `rbe_0')
            post draws (`i') ("h2_F") (r(F)) (.)

            reg tobinq r rdk rbe denmark belgium $controls i.year, vce(cluster newid)
            post draws (`i') ("p_rdk") (_b[rdk])     (_se[rdk])
            post draws (`i') ("p_rbe") (_b[rbe])     (_se[rbe])
            post draws (`i') ("p_dk")  (_b[denmark]) (_se[denmark])
            post draws (`i') ("p_be")  (_b[belgium]) (_se[belgium])
            lincom rdk - rbe
            post draws (`i') ("p_dk_be") (r(estimate)) (r(se))
        }
    }
    postclose draws

    * p-values
    display _n "==================== bootstrap, all firm-years, R&D / `m' ===================="
    use "$out/draws_`m'.dta", clear

    estimates restore h1
    count if stat == "r2" & abs((b - _b[r2]) / se) >= abs(_b[r2] / _se[r2])
    display "R&D squared (H1):             p = " %5.3f (r(N) + 1) / ($reps + 1)
    test r r2
    count if stat == "h1_F" & b >= r(F)
    display "R&D terms zero (H1):          p = " %5.3f (r(N) + 1) / ($reps + 1)

    estimates restore h2
    count if stat == "rdk" & abs((b - _b[rdk]) / se) >= abs(_b[rdk] / _se[rdk])
    display "R&D x Denmark (firm FE):      p = " %5.3f (r(N) + 1) / ($reps + 1)
    count if stat == "rbe" & abs((b - _b[rbe]) / se) >= abs(_b[rbe] / _se[rbe])
    display "R&D x Belgium (firm FE):      p = " %5.3f (r(N) + 1) / ($reps + 1)
    lincom rdk - rbe
    count if stat == "dk_be" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
    display "Denmark = Belgium (firm FE):  p = " %5.3f (r(N) + 1) / ($reps + 1)
    test rdk rbe
    count if stat == "h2_F" & b >= r(F)
    display "both interactions zero:       p = " %5.3f (r(N) + 1) / ($reps + 1)

    estimates restore pooled
    count if stat == "p_rdk" & abs((b - _b[rdk]) / se) >= abs(_b[rdk] / _se[rdk])
    display "R&D x Denmark (pooled):       p = " %5.3f (r(N) + 1) / ($reps + 1)
    count if stat == "p_rbe" & abs((b - _b[rbe]) / se) >= abs(_b[rbe] / _se[rbe])
    display "R&D x Belgium (pooled):       p = " %5.3f (r(N) + 1) / ($reps + 1)
    lincom rdk - rbe
    count if stat == "p_dk_be" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
    display "Denmark = Belgium (pooled):   p = " %5.3f (r(N) + 1) / ($reps + 1)
    count if stat == "p_dk" & abs((b - _b[denmark]) / se) >= abs(_b[denmark] / _se[denmark])
    display "Denmark dummy (pooled):       p = " %5.3f (r(N) + 1) / ($reps + 1)
    count if stat == "p_be" & abs((b - _b[belgium]) / se) >= abs(_b[belgium] / _se[belgium])
    display "Belgium dummy (pooled):       p = " %5.3f (r(N) + 1) / ($reps + 1)

    * turning point (Appendix B1, Part 2)
    keep if inlist(stat, "r", "r2")
    reshape wide b se, i(draw) j(stat) string
    gen tp = -br / (2 * br2)
    _pctile tp, p(2.5 5 50 95 97.5)
    display "turning point: 95% interval " %5.3f r(r1) " to " %5.3f r(r5) ///
        ", 90% interval " %5.3f r(r2) " to " %5.3f r(r4) ", median " %5.3f r(r3)
    count if br < 0 & br2 > 0
    display "share of draws with a U-shape: " %5.3f r(N) / $reps
    count if tp > 0 & tp < `rmax'
    display "share of draws with the turning point inside the data: " %5.3f r(N) / $reps
}

*------------------------------------------------------------------------------
* 7.2 Lag models on the common sample: Table 2 columns 3 to 6, Table 3 column 4, Appendix B1 Part 3,
*     Appendix C1 Part 2 (run twice: R&D / total assets, then R&D / tangible assets for Appendix E3)
*------------------------------------------------------------------------------
foreach m in assets tangible {
    if "`m'" == "assets" {
        use "$out/analysis.dta", clear
        keep if s_common
        gen double r0 = rd
        forvalues j = 1/3 {
            gen double r`j' = rd_l`j'
        }
        local seed = $seed + 10
    }
    else {
        use "$out/analysis_tangible.dta", clear
        keep if s_tang_c
        gen double r0 = rt
        forvalues j = 1/3 {
            gen double r`j' = rt_l`j'
        }
        local seed = $seed + 16
    }
    * r0 is R&D in year t, r1 in year t-1 and so on; q is the square, k the interaction with
    * Denmark and e the interaction with Belgium
    forvalues j = 0/3 {
        gen double q`j' = r`j'^2
        gen double k`j' = r`j' * denmark
        gen double e`j' = r`j' * belgium
    }
    keep firm_id year tobinq r? q? k? e? $controls
    xtset, clear
    sort firm_id year
    save "$out/boot_data.dta", replace

    * the models with no lags to three lags, and their long-run sums
    local h1_0 "r0 q0"
    local h1_1 "r0 q0 r1 q1"
    local h1_2 "r0 q0 r1 q1 r2 q2"
    local h1_3 "r0 q0 r1 q1 r2 q2 r3 q3"
    local h2_0 "r0 k0 e0"
    local h2_1 "r0 k0 e0 r1 k1 e1"
    local h2_2 "r0 k0 e0 r1 k1 e1 r2 k2 e2"
    local h2_3 "r0 k0 e0 r1 k1 e1 r2 k2 e2 r3 k3 e3"
    local B_0 "r0"
    local B_1 "r0 + r1"
    local B_2 "r0 + r1 + r2"
    local B_3 "r0 + r1 + r2 + r3"
    local G_0 "q0"
    local G_1 "q0 + q1"
    local G_2 "q0 + q1 + q2"
    local G_3 "q0 + q1 + q2 + q3"
    local K_0 "k0"
    local K_1 "k0 + k1"
    local K_2 "k0 + k1 + k2"
    local K_3 "k0 + k1 + k2 + k3"
    local E_0 "e0"
    local E_1 "e0 + e1"
    local E_2 "e0 + e1 + e2"
    local E_3 "e0 + e1 + e2 + e3"
    local D_0 "k0 - e0"
    local D_1 "k0 + k1 - e0 - e1"
    local D_2 "k0 + k1 + k2 - e0 - e1 - e2"
    local D_3 "k0 + k1 + k2 + k3 - e0 - e1 - e2 - e3"

    * original models, and the original estimates that centre the tests in the draws
    forvalues q = 0/3 {
        areg tobinq `h1_`q'' $controls i.year, absorb(firm_id) vce(cluster firm_id)
        estimates store lag_h1_`q'
        local oR`q' = _b[r`q']                   // newest lag and its square
        local oQ`q' = _b[q`q']
        lincom `B_`q''
        local oB`q' = r(estimate)
        lincom `G_`q''
        local oG`q' = r(estimate)

        areg tobinq `h2_`q'' $controls i.year, absorb(firm_id) vce(cluster firm_id)
        estimates store lag_h2_`q'
        forvalues j = 1/`q' {
            local or`q'_`j' = _b[r`j']           // lag terms
            local ok`q'_`j' = _b[k`j']
            local oe`q'_`j' = _b[e`j']
        }
        lincom `K_`q''
        local oK`q' = r(estimate)
        lincom `E_`q''
        local oE`q' = r(estimate)
    }

    * the draws
    postfile draws draw str10 stat b se using "$out/draws_lags_`m'.dta", replace
    set seed `seed'
    quietly {
        forvalues i = 1/$reps {
            use "$out/boot_data.dta", clear
            bsample, cluster(firm_id) idcluster(newid)
            forvalues q = 0/3 {
                areg tobinq `h1_`q'' $controls i.year, absorb(newid) vce(cluster newid)
                lincom `B_`q''
                post draws (`i') ("B`q'") (r(estimate)) (r(se))
                lincom `G_`q''
                post draws (`i') ("G`q'") (r(estimate)) (r(se))
                test (`B_`q'' = `oB`q'') (`G_`q'' = `oG`q'')
                post draws (`i') ("BG`q'") (r(F)) (.)
                test (r`q' = `oR`q'') (q`q' = `oQ`q'')
                post draws (`i') ("new`q'") (r(F)) (.)

                areg tobinq `h2_`q'' $controls i.year, absorb(newid) vce(cluster newid)
                lincom `K_`q''
                post draws (`i') ("K`q'") (r(estimate)) (r(se))
                lincom `E_`q''
                post draws (`i') ("E`q'") (r(estimate)) (r(se))
                lincom `D_`q''
                post draws (`i') ("D`q'") (r(estimate)) (r(se))
                test (`K_`q'' = `oK`q'') (`E_`q'' = `oE`q'')
                post draws (`i') ("KE`q'") (r(F)) (.)
                if `q' == 1 test (r1 = `or1_1') (k1 = `ok1_1') (e1 = `oe1_1')
                if `q' == 2 test (r1 = `or2_1') (k1 = `ok2_1') (e1 = `oe2_1') ///
                                 (r2 = `or2_2') (k2 = `ok2_2') (e2 = `oe2_2')
                if `q' == 3 test (r1 = `or3_1') (k1 = `ok3_1') (e1 = `oe3_1') ///
                                 (r2 = `or3_2') (k2 = `ok3_2') (e2 = `oe3_2') ///
                                 (r3 = `or3_3') (k3 = `ok3_3') (e3 = `oe3_3')
                if `q' > 0 post draws (`i') ("lag`q'") (r(F)) (.)
            }
        }
    }
    postclose draws

    * p-values
    use "$out/draws_lags_`m'.dta", clear
    forvalues q = 0/3 {
        display _n "==================== bootstrap, `q' lags, R&D / `m' ===================="
        estimates restore lag_h1_`q'
        lincom `G_`q''
        count if stat == "G`q'" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
        display "long-run squared term G:      p = " %5.3f (r(N) + 1) / ($reps + 1)
        test (`B_`q'' = 0) (`G_`q'' = 0)
        count if stat == "BG`q'" & b >= r(F)
        display "long-run terms B and G zero:  p = " %5.3f (r(N) + 1) / ($reps + 1)
        if `q' > 0 {
            test r`q' q`q'
            count if stat == "new`q'" & b >= r(F)
            display "newest lag zero:              p = " %5.3f (r(N) + 1) / ($reps + 1)
        }

        estimates restore lag_h2_`q'
        lincom `K_`q''
        count if stat == "K`q'" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
        display "long-run difference, Denmark: p = " %5.3f (r(N) + 1) / ($reps + 1)
        lincom `E_`q''
        count if stat == "E`q'" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
        display "long-run difference, Belgium: p = " %5.3f (r(N) + 1) / ($reps + 1)
        lincom `D_`q''
        count if stat == "D`q'" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
        display "Denmark = Belgium:            p = " %5.3f (r(N) + 1) / ($reps + 1)
        test (`K_`q'' = 0) (`E_`q'' = 0)
        count if stat == "KE`q'" & b >= r(F)
        display "both differences zero:        p = " %5.3f (r(N) + 1) / ($reps + 1)
        if `q' == 1 test r1 k1 e1
        if `q' == 2 test r1 k1 e1 r2 k2 e2
        if `q' == 3 test r1 k1 e1 r2 k2 e2 r3 k3 e3
        if `q' > 0 {
            count if stat == "lag`q'" & b >= r(F)
            display "lag terms zero (H2):          p = " %5.3f (r(N) + 1) / ($reps + 1)
        }
    }
    * turning points of the long-run curves
    keep if inlist(stat, "B0", "B1", "B2", "B3", "G0", "G1", "G2", "G3")
    reshape wide b se, i(draw) j(stat) string
    forvalues q = 0/3 {
        gen tp`q' = -bB`q' / (2 * bG`q')
        _pctile tp`q', p(2.5 97.5)
        display "`q' lags, R&D / `m': turning point, 95% interval " %5.2f r(r1) " to " %5.2f r(r2)
    }
}

*------------------------------------------------------------------------------
* 7.3 A fourth lag: Appendix B1, Part 4 (three and four lags on the four-lag sample)
*------------------------------------------------------------------------------
use "$out/analysis.dta", clear
keep if s_lag4
keep firm_id year tobinq rd rd_sq rd_l? rdsq_l? $controls
xtset, clear
sort firm_id year
save "$out/boot_data.dta", replace

local m3 "rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 rd_l3 rdsq_l3"
local m4 "rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 rd_l3 rdsq_l3 rd_l4 rdsq_l4"
local B3 "rd + rd_l1 + rd_l2 + rd_l3"
local G3 "rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3"
local B4 "rd + rd_l1 + rd_l2 + rd_l3 + rd_l4"
local G4 "rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3 + rdsq_l4"

* original models
foreach q in 3 4 {
    areg tobinq `m`q'' $controls i.year, absorb(firm_id) vce(cluster firm_id)
    estimates store lag4_`q'
    local oR`q' = _b[rd_l`q']
    local oQ`q' = _b[rdsq_l`q']
    lincom `B`q''
    local oB`q' = r(estimate)
    lincom `G`q''
    local oG`q' = r(estimate)
}

* the draws
postfile draws draw str10 stat b se using "$out/draws_lag4.dta", replace
set seed `=$seed + 13'
quietly {
    forvalues i = 1/$reps {
        use "$out/boot_data.dta", clear
        bsample, cluster(firm_id) idcluster(newid)
        foreach q in 3 4 {
            areg tobinq `m`q'' $controls i.year, absorb(newid) vce(cluster newid)
            lincom `B`q''
            post draws (`i') ("B`q'") (r(estimate)) (r(se))
            lincom `G`q''
            post draws (`i') ("G`q'") (r(estimate)) (r(se))
            test (`B`q'' = `oB`q'') (`G`q'' = `oG`q'')
            post draws (`i') ("BG`q'") (r(F)) (.)
            test (rd_l`q' = `oR`q'') (rdsq_l`q' = `oQ`q'')
            post draws (`i') ("new`q'") (r(F)) (.)
        }
    }
}
postclose draws

* p-values
use "$out/draws_lag4.dta", clear
foreach q in 3 4 {
    display _n "==================== bootstrap, four-lag sample, `q' lags ===================="
    estimates restore lag4_`q'
    lincom `G`q''
    count if stat == "G`q'" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
    display "long-run squared term: p = " %5.3f (r(N) + 1) / ($reps + 1)
    test (`B`q'' = 0) (`G`q'' = 0)
    count if stat == "BG`q'" & b >= r(F)
    display "R&D terms zero:        p = " %5.3f (r(N) + 1) / ($reps + 1)
    test rd_l`q' rdsq_l`q'
    count if stat == "new`q'" & b >= r(F)
    display "newest lag zero:       p = " %5.3f (r(N) + 1) / ($reps + 1)
}
keep if inlist(stat, "B3", "G3", "B4", "G4")
reshape wide b se, i(draw) j(stat) string
foreach q in 3 4 {
    gen tp`q' = -bB`q' / (2 * bG`q')
    _pctile tp`q', p(2.5 97.5)
    display "`q' lags: turning point, 95% interval " %5.2f r(r1) " to " %5.2f r(r2)
}

*------------------------------------------------------------------------------
* 7.4 Country-by-year fixed effects: Table 3 columns 3 and 5, Appendix B3 columns 2 and 6
*------------------------------------------------------------------------------
foreach c in 2 6 {
    use "$out/analysis.dta", clear
    if `c' == 2 {
        keep if reg_samp
        local h1 "rd rd_sq"
        local h2 "rd rd_dk rd_be"
        local B  "rd"
        local G  "rd_sq"
        local K  "rd_dk"
        local E  "rd_be"
        local D  "rd_dk - rd_be"
        local seed = $seed + 50
    }
    else {
        keep if s_common
        local h1 "rd rd_sq rd_l1 rdsq_l1 rd_l2 rdsq_l2 rd_l3 rdsq_l3"
        local h2 "rd rd_l1 rd_l2 rd_l3 rd_dk rddk_l1 rddk_l2 rddk_l3 rd_be rdbe_l1 rdbe_l2 rdbe_l3"
        local B  "rd + rd_l1 + rd_l2 + rd_l3"
        local G  "rd_sq + rdsq_l1 + rdsq_l2 + rdsq_l3"
        local K  "rd_dk + rddk_l1 + rddk_l2 + rddk_l3"
        local E  "rd_be + rdbe_l1 + rdbe_l2 + rdbe_l3"
        local D  "rd_dk + rddk_l1 + rddk_l2 + rddk_l3 - rd_be - rdbe_l1 - rdbe_l2 - rdbe_l3"
        local seed = $seed + 51
    }
    keep firm_id year cy_id tobinq rd rd_sq rd_dk rd_be rd_l? rdsq_l? rddk_l? rdbe_l? $controls
    xtset, clear
    sort firm_id year
    save "$out/boot_data.dta", replace

    * original models
    areg tobinq `h1' $controls i.cy_id, absorb(firm_id) vce(cluster firm_id)
    estimates store cy_h1
    areg tobinq `h2' $controls i.cy_id, absorb(firm_id) vce(cluster firm_id)
    estimates store cy_h2
    lincom `K'
    local oK = r(estimate)
    lincom `E'
    local oE = r(estimate)

    * the draws
    postfile draws draw str10 stat b se using "$out/draws_cy`c'.dta", replace
    set seed `seed'
    quietly {
        forvalues i = 1/$reps {
            use "$out/boot_data.dta", clear
            bsample, cluster(firm_id) idcluster(newid)
            areg tobinq `h1' $controls i.cy_id, absorb(newid) vce(cluster newid)
            lincom `B'
            post draws (`i') ("B") (r(estimate)) (r(se))
            lincom `G'
            post draws (`i') ("G") (r(estimate)) (r(se))
            areg tobinq `h2' $controls i.cy_id, absorb(newid) vce(cluster newid)
            lincom `K'
            post draws (`i') ("K") (r(estimate)) (r(se))
            lincom `E'
            post draws (`i') ("E") (r(estimate)) (r(se))
            lincom `D'
            post draws (`i') ("D") (r(estimate)) (r(se))
            test (`K' = `oK') (`E' = `oE')
            post draws (`i') ("KE") (r(F)) (.)
        }
    }
    postclose draws

    * p-values
    display _n "==================== bootstrap, country-by-year fixed effects, column `c' of Table 2 ===================="
    use "$out/draws_cy`c'.dta", clear
    estimates restore cy_h1
    lincom `G'
    count if stat == "G" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
    display "squared term (H1):    p = " %5.3f (r(N) + 1) / ($reps + 1)
    estimates restore cy_h2
    lincom `K'
    count if stat == "K" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
    display "R&D x Denmark:        p = " %5.3f (r(N) + 1) / ($reps + 1)
    lincom `E'
    count if stat == "E" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
    display "R&D x Belgium:        p = " %5.3f (r(N) + 1) / ($reps + 1)
    lincom `D'
    count if stat == "D" & abs((b - r(estimate)) / se) >= abs(r(estimate) / r(se))
    display "Denmark = Belgium:    p = " %5.3f (r(N) + 1) / ($reps + 1)
    test (`K' = 0) (`E' = 0)
    count if stat == "KE" & b >= r(F)
    display "country terms zero:   p = " %5.3f (r(N) + 1) / ($reps + 1)
    keep if inlist(stat, "B", "G")
    reshape wide b se, i(draw) j(stat) string
    gen tp = -bB / (2 * bG)
    _pctile tp, p(2.5 97.5)
    display "turning point, 95% interval " %5.2f r(r1) " to " %5.2f r(r2)
}


log close
