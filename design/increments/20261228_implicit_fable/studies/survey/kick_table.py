import csv,sys
R=list(csv.DictReader(open('kick.csv')))
for rt in ('0.001','1e-06'):
    kts=['0','0.1','1','10','100','1000'] if rt=='0.001' else ['0','0.1','1','10','100']
    for wT in ('10','100','10000'):
        print(f'\nreltol {rt}, wf*Ts = {wT}: attempts per tick (nf_step per tick) [err/tol at ticks] against K/reltol')
        print('method'.ljust(14)+''.join(k.rjust(22) for k in kts))
        seen=[]
        for r in R:
            if r['method'] not in seen: seen.append(r['method'])
        order=['BS3','DP5','ROCK2','Rosenbrock23','ROS3P','Rodas3','Rodas3P','ROS3PRL2','ROS34PW2_J1','ROS34PRw_J1','Rodas4','Rodas4P','Rodas5P','TRBDF2','Kvaerno3','KenCarp3','KenCarp4','Kvaerno5','TRBDF2_N','KenCarp4_N','RadauIIA5','QNDF','FBDF']
        for m in [o for o in order if o in seen]:
            l=m.ljust(14)
            for k in kts:
                q=[r for r in R if r['method']==m and r['reltol'] in(rt,rt.replace('e-06','e-6')) and r['wfTs']==wT and r['K_over_tol']==k]
                if not q: l+='-'.rjust(22); continue
                r=q[0]; l+=f"{float(r['acc_per_tick'])+float(r['rej_per_tick']):.1f} ({float(r['nf_per_tick']):.0f}) [{float(r['err_rng_tick']):.2g}]".rjust(22)
            print(l)
