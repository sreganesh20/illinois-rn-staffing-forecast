# Illinois RN Weekend Staffing Forecast

**Can nursing homes anticipate a weekend decline in registered nurse coverage using records through Thursday?**

A reproducible healthcare analytics study using six quarters of CMS Payroll-Based Journal (PBJ) data. The project combines a pooled dynamic linear regression, calendar-aligned feature engineering, chronological validation and uncertainty analysis to evaluate a limited-capacity schedule-review workflow.

![Forecast accuracy and review performance across 39 held-out weekends](figures/results_summary.png)

[Technical report (PDF)](docs/technical_report.pdf) · [Data provenance](data/README.md) · [Model implementation](analysis.R) · [Independent Python audit](audit/verify.py)

## Results at a glance

The regression reduced average weekly mean absolute error from **5.48 to 5.20 RN minutes per resident-day (5.05%)**. It improved average error on every one of the 39 held-out weekends. At a capacity of ten reviews per Friday, it captured 182 of the 390 largest observed declines, compared with 174 for the four-week average. The ranking improvement remains uncertain.

| Forecast | Test MAE ↓ | Top-ten hits ↑ |
|---|---:|---:|
| Previous weekend | 7.881 | 119 / 390 |
| Original spring regression | 6.732 | 127 / 390 |
| Four-week rolling average | 5.481 | 174 / 390 |
| Regression with four-week history, short fit | 5.264 | 171 / 390 |
| **Final pooled regression** | **5.204** | **182 / 390** |

All five forecasts are evaluated on the same 25,524 facility-weekends. MAE averages the error within each weekend first, then gives each of the 39 weekends equal weight. Hits count the overlap of the predicted and observed top-ten drops across those weekends.

## The decision

A Friday reviewer has time to examine only a limited number of schedules. Let $W$ denote a home's Monday–Thursday RN coverage and $Y$ its upcoming Saturday–Sunday coverage. We forecast $Y$ and rank homes by $W-\widehat{Y}$, with larger positive values indicating larger predicted declines. This is a schedule-review prioritization score. It measures a change from the home's own recent weekdays.

Coverage in RN minutes per resident-day is calculated as

$$
\mathrm{coverage}(A)=\frac{60\sum_{d\in A}\mathrm{RN\ hours}_d}{\sum_{d\in A}\mathrm{resident\ census}_d}.
$$

Both days of the weekend are combined using the sum of resident-days. The analysis is retrospective and assumes that an operational reviewer could access finalized internal records for the preceding days. Public PBJ files are published quarterly.

## Data and validation

| Stage | Time window | Observations |
|---|---|---:|
| Raw CMS PBJ data | Jan 2025–Jun 2026 | 359,448 daily rows, 666 facilities |
| Final estimation | Feb 8–Sep 27, 2025 | 22,421 facility-weekends, 34 weekends |
| Chronological holdout | Oct 4, 2025–Jun 27, 2026 | 25,524 facility-weekends, 39 weekends, 657 facilities |

Calendar joins preserve the exact preceding weeks. Each complete weekday/weekend period has positive resident census on all required days. Predictors use records through Thursday and prior completed weekends. The cohort consists of homes present in the original spring sample with sufficient histories. Coefficients stay fixed across the holdout while observed weekends enter subsequent forecasts' histories.

## Regression specification

For home $i$ and weekend $t$, let $M$ be the mean of its four previous weekend coverage rates, $L$ the last weekend, $W$ the current Monday–Thursday coverage, and $C$ the change in average Monday–Thursday resident census from the previous week, divided by ten.

The fitted equation in the deviation parameterization is

$$
\widehat{Y}=-0.056+0.979M+0.223(W-M)-0.225(L-M)-2.299C.
$$

The original design is fitted in base R using ordinary least squares. The reparameterization preserves fitted values and clarifies how the model adjusts the rolling baseline.

| Term | Coefficient | Facility-clustered 95% CI |
|---|---:|---:|
| Intercept | −0.056 | [−0.472, 0.360] |
| Four-week mean | 0.979 | [0.966, 0.993] |
| Weekday deviation | 0.223 | [0.166, 0.280] |
| Last-weekend deviation | −0.225 | [−0.331, −0.119] |
| Census change per ten residents | −2.299 | [−2.812, −1.787] |

The slopes are conditional associations. Because the predictors include lagged outcomes and repeated observations from each home, classical independent-error inference would require stronger assumptions. The analysis uses a manually implemented facility-clustered CR1 covariance estimator and t-based intervals. Clustering addresses within-home error dependence under the working assumptions. Endogeneity and shocks shared across homes remain limitations.

## What the regression adds

![Comparison of weekly MAE across all 39 test weekends](figures/weekly.png)

- **History matters.** Omitting only the four-week mean and refitting on identical training rows increased test MAE from 5.204 to 6.717. The reduced regression retained last-weekend coverage.
- **The naive benchmark is strong.** The correlation between its forecasts and regression forecasts was 0.993. A supplementary regression using only an intercept and the four-week mean achieved MAE 5.477, very close to the baseline's 5.481. Most of the incremental gain arose jointly from the remaining predictors.
- **Uncertainty matters.** A paired circular block bootstrap with 4,000 replicates and four-week blocks yielded a 95% interval of [−0.313, −0.238] for regression minus baseline MAE. The corresponding top-ten hit difference per Friday was +0.205, with interval [−0.051, +0.487]. Block lengths of two and eight weeks gave the same qualitative conclusion.

![Matched training-row ablation](figures/history.png)

The holdout was used for supplementary comparisons after the primary evaluation. On the 25,508 test cases with eight complete prior weekends, the eight-week average achieved 5.597 MAE, the four-week average 5.481, and the full regression 5.204. These exploratory checks clarify benchmark choice and do not provide an additional untouched test set.

## Decision quality and robustness

![Top-ten hits by quarter](figures/quarters.png)

| Reviews per weekend | Four-week average | Regression |
|---:|---:|---:|
| 5 | 81 / 195 | 81 / 195 |
| 10 | 174 / 390 | 182 / 390 |
| 20 | 400 / 780 | 395 / 780 |

Seven of the eight net additional top-ten hits occurred in the first test quarter. Removing the most influential facility from both fitting and testing narrowed the hit advantage to 182 versus 179. Error was higher among smaller homes, which can experience large per-resident changes from a single staffing shift. See the [capacity sensitivity](figures/review_capacity.png) and [error by facility size](figures/facility_size.png) charts.

![Training residuals and normal quantile diagnostics](figures/diag.png)

The residual plots show heavy tails and varying spread. Adjacent within-home training residuals had correlation 0.084. Thirty-five test predictions were negative. Flooring forecasts at zero left rounded MAE and top-ten hits unchanged. Full results and division by census group are available in the [results directory](results/).

## Reproduce locally

The six compressed Illinois extracts are included (about 2.1 MB total). A full run needs R and Python with the packages listed in [requirements.txt](requirements.txt). The primary analysis uses base R only.

From the repository root, in a terminal or PowerShell:

```bash
python -m pip install -r requirements.txt
Rscript analysis.R
python audit/verify.py
python source/make_figures.py
```

The following alternative plotting script regenerates the seven base-R figures:

```bash
Rscript plot_staffing_results.R
```

Python can verify the included frozen R outputs and regenerate the published figures without an R installation. Run the primary R command to refit the model and regenerate the results first. The independent audit reconstructs the daily panel, five forecasts per test row, 195 weekly evaluations, 1,950 ordered shortlist entries and the clustered coefficient intervals. It also regenerates the exploratory benchmark comparisons. The original national files are optional for rerunning the analysis; [data provenance](data/README.md) explains how to rebuild the extracts.

## Repository layout

| Path | Purpose |
|---|---|
| `analysis.R` | Data engineering, model estimation, CR1 inference, holdout evaluation, block bootstrap and sensitivity analyses |
| `plot_staffing_results.R` | Seven supplementary visualizations using base R |
| `audit/` | Independent Python reconstruction, verification output and exploratory benchmarks |
| `source/` | CMS extract preparation and Python figure generation |
| `data/` | Six compressed daily extracts and national-source checksums |
| `results/` | Coefficients, diagnostics, predictions, weekly metrics and shortlists |
| `figures/` | Data-driven visualizations |
| `docs/` | Public-facing technical report |

## Scope and limitations

- Paid RN hours are a proxy for staffing availability. The CMS job category separates administrative RNs and directors of nursing. Recorded zero hours can also reflect no hours reported.
- Resident acuity, planned rosters, shift-level assignments and real-time staffing availability are unavailable in the public data. The model estimates reported coverage and relative decline, so a chronically low-coverage facility can receive a low review score.
- No validated threshold for acceptable forecast error or external roster forecast is available. A practical pilot would need both.
- This is retrospective evidence from returning Illinois nursing homes. Generalization to new facilities, other states and later periods needs further testing.

The principal conclusion is that recent weekend history provides most of the forecasting signal, while a transparent dynamic regression adds a modest, consistent reduction in average forecasting error. The case for operational ranking superiority is less certain.

## Author and sources

**Sre Ganesh Subramaniam Ramanathan** — M.S. Data Science, Illinois Institute of Technology. Individual MATH 564 Regression project, Fall 2026. Analysis and documentation developed with AI-assisted programming and independently checked through a second implementation.

- [CMS PBJ Daily Nurse Staffing data](https://data.cms.gov/quality-of-care/payroll-based-journal-daily-nurse-staffing)
- [CMS PBJ data dictionary](https://data.cms.gov/resources/payroll-based-journal-daily-nurse-staffing-data-dictionary)
- [CMS PBJ methodology](https://data.cms.gov/resources/payroll-based-journal-methodology)
- [Manuel Arellano, Dynamic Panel Data Models II: Lags and Predetermined Variables (2009)](https://www.cemfi.es/~arellano/predetermined-variables-class-note.pdf)
