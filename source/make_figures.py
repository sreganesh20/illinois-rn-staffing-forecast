from pathlib import Path
import pandas as pd, numpy as np
import matplotlib as mpl
mpl.use('Agg')
import matplotlib.pyplot as plt
from scipy.stats import probplot
ROOT = Path(__file__).resolve().parents[1]
R = ROOT / 'results'
A = ROOT / 'figures'
A.mkdir(exist_ok=True)
B='#153FA0'; D='#B42C39'; K='#171719'; G='#5F6065'
mpl.rcParams.update({'font.family':'DejaVu Sans','font.size':11,'axes.spines.top':False,'axes.spines.right':False,'axes.labelcolor':K,'text.color':K,'axes.edgecolor':K,'axes.spines.left':False,'xtick.color':K,'ytick.color':K,'axes.axisbelow':True})
def csv(n):return pd.read_csv(R/(n+'.csv'),dtype={'PROVNUM':str})
def finish(f,n):
 f.tight_layout(pad=1.05);f.savefig(A/(n+'.png'),dpi=230,bbox_inches='tight',pad_inches=.06,facecolor='white');plt.close(f)
def dot(n,names,values,cols,label,xmax):
 f,a=plt.subplots(figsize=(7.2,2))
 for i,(x,c) in enumerate(zip(values,cols)):
  a.plot([0,x],[i,i],color='#DADADD',lw=1.8);a.scatter(x,i,s=65,color=c,zorder=3);a.text(x+xmax*.024,i,f'{x:.2f}',va='center',weight='bold',color=c)
 a.set(yticks=range(len(names)),yticklabels=names,xlim=(0,xmax),ylim=(len(names)-.6,-.4),xlabel=label);a.grid(axis='x',color='#E5E5E7',lw=.5);a.tick_params(axis='y',length=0);finish(f,n)
t=csv('training_panel').query('PROVNUM=="145000" and saturday=="2025-04-19"').iloc[0]
d=csv('diagnostics'); ex=d.query('PROVNUM=="145000" and saturday=="2025-04-19"').iloc[0]
dot('case',['Weekday observed','Weekend fitted','Weekend observed'],[t.W,ex.fitted,t.Y],[K,B,K],'Paid RN minutes per resident-day',26)
o=csv('overall').query('budget==10').set_index('method')
dot('history',['Regression omitting M','Four-week average','Full regression'],[csv('matched_history_ablation').mae.iloc[0],o.loc['rolling4','mae'],o.loc['final','mae']],[K,D,B],'Mean absolute error (minutes per resident-day)',8.2)
w=csv('weekly_metrics').query('budget==10').pivot(index='saturday',columns='method',values='mae')
f,a=plt.subplots(figsize=(7.6,2.7)); xx=np.arange(1,40)
for k,n,c,ls in [('basic','Spring regression',K,':'),('rolling4','Four-week average',D,'--'),('final','Full regression',B,'-')]:a.plot(xx,w[k],label=n,color=c,ls=ls,lw=2)
a.set(xlim=(1,39),xticks=[1,7,13,20,26,33,39],xlabel='Test weekend (October 2025 to June 2026)',ylabel='Mean absolute error\n(min/resident-day)');a.legend(loc='upper center',bbox_to_anchor=(.5,1.28),ncol=3,frameon=False,fontsize=10);a.grid(axis='y',color='#E3E3E5');finish(f,'weekly')
f,axs=plt.subplots(1,2,figsize=(7.6,3.2))
a=axs[0];a.scatter(d.fitted,d.residual,s=3,color=B,alpha=.16,linewidths=0);a.axhline(0,color=K,lw=1);a.set(xlabel='Fitted coverage',ylabel='Observed − fitted',title='Residuals by fitted level')
a=axs[1];x,y=probplot(d.residual,fit=False);a.scatter(x,y,s=3,color=B,alpha=.45,linewidths=0);s,h=np.polyfit(np.quantile(x,[.25,.75]),np.quantile(y,[.25,.75]),1);a.plot(x,x*s+h,color=K,lw=1.4);a.set(xlabel='Standard normal quantile',ylabel='Ordered residual',title='Normal Q–Q plot');finish(f,'diag')
q=csv('quarters').query('budget==10').pivot(index='quarter',columns='method',values='hits')
f,a=plt.subplots(figsize=(7.3,2.4));xx=np.arange(3)
for k,c,n,dx in [('rolling4',D,'Four-week average',-.18),('final',B,'Full regression',.18)]:
 bars=a.bar(xx+dx,q[k],.33,color=c,label=n);a.bar_label(bars,padding=1)
a.set(xticks=xx,xticklabels=['Oct–Dec 2025','Jan–Mar 2026','Apr–Jun 2026'],ylim=(0,74),ylabel='Hits out of 130');a.legend(loc='upper center',bbox_to_anchor=(.5,1.24),ncol=2,frameon=False);finish(f,'quarters')

# Portfolio overview for the README and project presentation.
base_mae = o.loc['rolling4', 'mae']
model_mae = o.loc['final', 'mae']
reduction = 100 * (base_mae - model_mae) / base_mae
base_hits = int(o.loc['rolling4', 'hits'])
model_hits = int(o.loc['final', 'hits'])
wins = int((w['final'] < w['rolling4']).sum())

fig = plt.figure(figsize=(10.5, 6.2), facecolor='#FFFFFF')
fig.text(.065, .927, 'Illinois RN weekend staffing forecast', fontsize=24, weight='bold', color=K)
fig.text(.065, .870, 'Retrospective evaluation  |  October 2025 – June 2026', fontsize=11, color=G)
for x, value, label in [
    (.065, f'{reduction:.2f}%', 'lower average weekly MAE'),
    (.40, f'{wins}/{len(w)}', 'weekends with lower MAE'),
    (.735, f'{model_hits}/{39*10}', 'top-ten drops captured'),
]:
    fig.text(x, .777, value, color=B, fontsize=30, weight='bold')
    fig.text(x, .735, label, color=K, fontsize=10.5)
ax = fig.add_axes([.09, .29, .84, .36])
for method, label, color, style in [
    ('rolling4', 'Four-week average', D, '--'),
    ('final', 'Full regression', B, '-'),
]:
    ax.plot(np.arange(1, len(w)+1), w[method], lw=2.3, color=color, ls=style, label=label)
ax.set(xlim=(1,len(w)), xticks=[1,7,13,20,26,33,39], xlabel='Held-out weekend', ylabel='MAE (RN min / resident-day)')
ax.grid(axis='y', color='#E3E3E5', lw=.65)
ax.legend(loc='upper center', bbox_to_anchor=(.5, 1.13), ncol=2, frameon=False, fontsize=10)
fig.text(.065, .155, f'Forecast error: {base_mae:.2f} → {model_mae:.2f} min/resident-day', fontsize=13, weight='bold', color=K)
fig.text(.065, .098, f'Review hits: {base_hits} → {model_hits} out of 390. Ranking advantage remains uncertain.', fontsize=10.5, color=G)
fig.savefig(A / 'results_summary.png', dpi=180, facecolor='white')
plt.close(fig)

# Sensitivity to reviewer capacity and facility size.
budget = csv('overall')
budget = budget[budget.method.isin(['rolling4', 'final'])].copy()
budget['capture_pct'] = 100 * budget.hits / (39 * budget.budget)
f, a = plt.subplots(figsize=(7.2, 3.1))
for method, label, color, marker in [
    ('rolling4', 'Four-week average', D, 's'),
    ('final', 'Full regression', B, 'o'),
]:
    rows = budget[budget.method == method].sort_values('budget')
    a.plot(rows.budget, rows.capture_pct, color=color, marker=marker, lw=2, label=label)
a.set(xticks=[5,10,20], xlabel='Homes reviewed per Friday', ylabel='Actual top-k drops captured (%)')
a.legend(frameon=False, ncol=2, loc='upper center', bbox_to_anchor=(.5, 1.16))
a.grid(axis='y',color='#E3E3E5')
finish(f,'review_capacity')

groups = csv('census_groups').set_index('size').loc[['under_50','50_to_under_100','100_plus']]
f, a = plt.subplots(figsize=(7.2, 3.0))
xx = np.arange(len(groups))
for column, label, color, dx in [
    ('rolling_error', 'Four-week average', D, -.18),
    ('final_error', 'Full regression', B, .18),
]:
    bars = a.bar(xx + dx, groups[column], .33, color=color, label=label)
    a.bar_label(bars, fmt='%.2f', padding=2, fontsize=10)
a.set(xticks=xx, xticklabels=['Under 50','50–99','100 or more'], xlabel='Average weekday census', ylabel='MAE (min/resident-day)', ylim=(0,10.5))
a.legend(frameon=False, ncol=2, loc='upper center', bbox_to_anchor=(.5, 1.16))
a.grid(axis='y',color='#E3E3E5')
finish(f,'facility_size')
