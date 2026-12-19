"""Independently reproduce the chronological evaluation. Run with Python, pandas and numpy."""
from pathlib import Path
import pandas as pd
import numpy as np
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "audit"
RESULTS = ROOT / "results"
KEY = ['PROVNUM', 'saturday']
quarters = sorted((ROOT / 'data').glob('*.csv.gz'))
daily = pd.concat([pd.read_csv(p, dtype={'PROVNUM':str}) for p in quarters], ignore_index=True)
assert not daily.duplicated(['PROVNUM','WorkDate']).any()
assert daily[['MDScensus','Hrs_RN']].notna().all().all() and (daily.Hrs_RN >= 0).all()
daily['date'] = pd.to_datetime(daily.WorkDate, format='%Y%m%d')
daily['dow'] = daily.date.dt.dayofweek
daily['saturday'] = daily.date + pd.to_timedelta(5-daily.dow, unit='D')

def period(days):
    source = daily[daily.dow.isin(days) & daily.MDScensus.gt(0)]
    tab = source.groupby(KEY).agg(days=('date','size'), hours=('Hrs_RN','sum'), residents=('MDScensus','sum'))
    tab = tab[tab.days == len(days)].copy()
    return pd.DataFrame({'minutes':60*tab.hours/tab.residents, 'census':tab.residents/len(days)})

panel = period(range(4)).rename(columns={'minutes':'weekday'})
panel = panel.join(period([5,6]).minutes.rename('weekend'))
panel['gap'] = panel.weekday-panel.weekend
for k in range(1,9):
    history = panel[['weekend','census','gap']].reset_index()
    history.saturday += pd.Timedelta(weeks=k)
    panel = panel.join(history.set_index(KEY).add_suffix(f'_{k}'))
panel['change'] = (panel.census-panel.census_1)/10
panel['mean4'] = panel[[f'weekend_{i}' for i in range(1,5)]].mean(axis=1,skipna=False)
panel = panel.reset_index()

basic = ['weekend_1','weekday','change']
extended = [*basic,'mean4']
def design(t, columns):
    return np.column_stack([np.ones(len(t)),t[columns].values])
def train(start, end, columns):
    t = panel[panel.saturday.between(start,end)].dropna(subset=[*columns,'weekend'])
    beta = np.linalg.lstsq(design(t,columns),t.weekend,rcond=None)[0]
    return t,beta
original,b1 = train('2025-04-19','2025-05-31',basic)
audit,b2 = train('2025-05-10','2025-05-31',extended)
long,b3 = train('2025-01-01','2025-09-27',extended)
forecast = panel[panel.saturday.between('2025-10-04','2026-06-27') & panel.PROVNUM.isin(original.PROVNUM)].dropna(subset=extended).copy()
forecast['repeat'] = forecast.weekend_1
forecast['original'] = design(forecast,basic)@b1
forecast['augmented'] = design(forecast,extended)@b2
forecast['long_refit'] = design(forecast,extended)@b3
methods = ['repeat','original','mean4','augmented','long_refit']
rows = []
for sat,group in forecast.groupby('saturday'):
    observed = group.dropna(subset=['gap'])
    actual = set(observed.sort_values(['gap','PROVNUM'],ascending=[False,True]).head(10).PROVNUM)
    for method in methods:
        selected = group.assign(score=group.weekday-group[method]).sort_values(['score','PROVNUM'],ascending=[False,True]).head(10)
        rows.append(dict(saturday=sat,quarter=str(sat.to_period('Q')),method=method,
                     eligible=len(group),scored=len(observed),unknown_selected=selected.gap.isna().sum(),
                     hits=len(actual.intersection(selected.PROVNUM)),mean_selected_gap=selected.gap.mean(),
                     mae=(observed.weekend-observed[method]).abs().mean()))
results = pd.DataFrame(rows)
results.to_csv(OUT/'independent_weekly.csv',index=False)
def summary(keys):
    return results.groupby(keys).agg(weeks=('saturday','size'),cases=('scored','sum'),mae=('mae','mean'),hits=('hits','sum'),
                    unknown=('unknown_selected','sum'),mean_selected_gap=('mean_selected_gap','mean')).reset_index()
q = summary(['quarter','method']); total = summary('method')
q.to_csv(OUT/'independent_quarters.csv',index=False)
total.to_csv(OUT/'independent_overall.csv',index=False)
print(q.to_string(index=False))
print(total.to_string(index=False))
print('Raw dates, IL homes, records:',daily.date.min(),daily.date.max(),daily.PROVNUM.nunique(),len(daily))
print('Scored returning homes:',forecast.dropna(subset=['weekend']).PROVNUM.nunique())
for name,sample,b in [('original',original,b1),('augmented',audit,b2),('long_refit',long,b3)]:
    print(name,'first and last training weekends, rows, weekends, coefficients:',sample.saturday.min(),sample.saturday.max(),len(sample),sample.saturday.nunique(),b)

# Compare independent per-facility forecasts, dates, observations and each ranking.
names = {'repeat':'last','original':'basic','mean4':'rolling4','augmented':'short','long_refit':'final'}
r = pd.read_csv(RESULTS/'friday_predictions.csv', dtype={'PROVNUM':str}, parse_dates=['saturday'])
checked = forecast.merge(r, on=KEY, how='outer', indicator=True, suffixes=('_py','_r'), validate='one_to_one')
assert (checked._merge=='both').all()
for py,rname in [('weekday','W'),('weekend','Y'),('gap_py','gap_r'),('change','change10'),*names.items()]:
    np.testing.assert_allclose(checked["mean4_py" if py=="mean4" else py],checked[rname],rtol=1e-10,atol=1e-8,equal_nan=True)
rw=pd.read_csv(RESULTS/'weekly_metrics.csv',parse_dates=['saturday']).query('budget==10')
rw=rw.merge(results.assign(method=results.method.map(names)),on=['saturday','method'],suffixes=('_r','_py'),validate='one_to_one')
assert len(rw)==39*5
for left,right in [('mae_r','mae_py'),('hits_r','hits_py'),('captured_gap','mean_selected_gap'),('scored_r','scored_py')]:
    np.testing.assert_allclose(rw[left],rw[right],rtol=1e-10,atol=1e-8)
ranks=pd.read_csv(RESULTS/'top10_shortlists.csv',dtype={'PROVNUM':str},parse_dates=['saturday'])
for day, frame in forecast.groupby('saturday'):
    for key, method in names.items():
        expected=frame.assign(score=frame.weekday-frame[key]).sort_values(['score','PROVNUM'],ascending=[False,True]).head(10).PROVNUM.tolist()
        got=ranks[(ranks.saturday==day)&(ranks.method==method)].sort_values('rank').PROVNUM.tolist()
        assert expected==got
assert len(daily) == 359448 and daily.PROVNUM.nunique() == 666
assert len(long) == 22421 and long.saturday.nunique() == 34
assert len(forecast) == 25524 and forecast.saturday.nunique() == 39
total = total.set_index("method")
assert total.loc["long_refit", "hits"] == 182 and total.loc["mean4", "hits"] == 174
np.testing.assert_allclose(total.loc[["long_refit", "mean4"], "mae"], [5.20445694391946, 5.48117270619587], rtol=1e-9)
print("PASS: independent daily reconstruction; all 25,524 cohort rows; five forecasts per row; 195 weekly evaluations; 1,950 ordered shortlist entries.")

# Compare the R facility-clustered CR1 covariance estimates against an
# independently constructed design in the deviation parameterization.
from scipy.stats import t as student_t
x = np.column_stack([
    np.ones(len(long)),
    long.mean4,
    long.weekday - long.mean4,
    long.weekend_1 - long.mean4,
    long.change,
])
beta = np.linalg.lstsq(x, long.weekend.to_numpy(), rcond=None)[0]
residual = long.weekend.to_numpy() - x @ beta
scores = pd.DataFrame(x * residual[:, None]).groupby(long.PROVNUM.to_numpy()).sum().to_numpy()
bread = np.linalg.inv(x.T @ x)
n, p = x.shape
g = scores.shape[0]
cov = (g / (g - 1)) * ((n - 1) / (n - p)) * bread @ (scores.T @ scores) @ bread
se = np.sqrt(np.diag(cov))
critical = student_t.ppf(.975, g - 1)
r_coef = pd.read_csv(RESULTS / "coefficients_rebased.csv")
np.testing.assert_allclose(r_coef[["estimate", "se", "lower", "upper"]],
    np.column_stack([beta, se, beta - critical*se, beta + critical*se]), rtol=1e-9, atol=1e-8)
print("PASS: independent facility-clustered CR1 coefficients, standard errors and confidence intervals.")

# Exploratory checks from the final report, performed after the holdout was
# inspected. Keep results separate from the five primary forecasts.
_, calibrated_beta = train("2025-01-01", "2025-09-27", ["mean4"])
forecast["calibrated_mean4"] = design(forecast, ["mean4"]) @ calibrated_beta
forecast["mean8"] = forecast[[f"weekend_{k}" for k in range(1, 9)]].mean(axis=1, skipna=False)

def summarize_alternative(frame, columns, cohort):
    rows = []
    for method in columns:
        errors = []
        hits = 0
        for _, group in frame.groupby("saturday"):
            observed = group.dropna(subset=["weekend"])
            actual = set(observed.sort_values(["gap", "PROVNUM"], ascending=[False, True]).head(10).PROVNUM)
            selected = group.assign(score=group.weekday-group[method]).sort_values(["score", "PROVNUM"], ascending=[False, True]).head(10)
            hits += selected.PROVNUM.isin(actual).sum()
            errors.append((observed.weekend-observed[method]).abs().mean())
        rows.append(dict(cohort=cohort, method=method, cases=len(frame), mae=np.mean(errors), hits=hits))
    return rows

extra = summarize_alternative(forecast, ["mean4", "calibrated_mean4", "long_refit"], "full")
matched = forecast.dropna(subset=["mean8"])
assert len(matched) == 25508
extra += summarize_alternative(matched, ["mean4", "mean8", "long_refit"], "matched_eight_week")
extra = pd.DataFrame(extra)
extra.to_csv(OUT / "exploratory_benchmarks.csv", index=False)
print(extra.to_string(index=False))

