import csv,os
R=list(csv.DictReader(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'followup.csv'))))
M=('ROS34PW2','Rodas4PW','Rodas4P2','Rodas5P')
def show(part,filt=lambda p:True):
    D={(r['problem'],r['method'],r['rtol'],r['variant']):r for r in R if r['part']==part}
    P=[];[P.append(k[0]) for k in D if k[0] not in P]; V=[];[V.append(k[3]) for k in D if k[3] not in V]
    for p in P:
        if not filt(p): continue
        for rt in ('0.001','1.0e-6'):
            print(p,rt)
            for v in V:
                print(f'   {v:16s}','  '.join((f"{r['attempts']}:{float(r['err']):.3g}" if r['status']=='ok' else r['status'])+(f"[{r['floor_rej']}/{r['floor_budget']}]" if r['floor_rej']!='0' or r['floor_budget']!='0' else '') +' '*3 for m in M for r in [D[(p,m,rt,v)]]))
show('c-quant'); show('d-jump',lambda p:'1000' not in p)
