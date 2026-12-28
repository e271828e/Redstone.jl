import csv,sys
R=list(csv.DictReader(open('dense.csv')))
sel=['ode23s','Rodas23W','ROS2S','Rodas3','Rodas3P','ROS34PW2','ROS34PRw','ROS3PRL2','Rodas4P','Rodas4P2','Rodas5P']
for p in sys.argv[2:]:
  print('==',p,'rtol',sys.argv[1],' cols: first-step rej, lambda*h med | per interpolant: overshoot med/max, frac>10% kick; err/tol med,max after tick; other steps max | endpoint err/tol med')
  for m in sel:
    rows=[r for r in R if r['problem']==p and r['method']==m and float(r['rtol'])==float(sys.argv[1])]
    if not rows: continue
    r0=rows[0]
    s=f"{m:9s} rej {r0['rej_after_tick']:>4s}/{r0['ticks']:<3s} lh {r0['lambda_h_median']:>7s} "
    for r in rows: s+=f"| {r['interp'][:4]} {float(r['overshoot_med']):7.3g}/{float(r['overshoot_max']):<7.3g} {float(r['frac_over10']):4.2f} ot {float(r['over_tol_med']):.2g}/{float(r['over_tol_max']):<.3g} e {float(r['err_tol_med']):7.3g},{float(r['err_tol_max']):7.3g} o {float(r['other_err_max']):7.3g} "
    print(s+f"| end {r0['end_err_med']}")
