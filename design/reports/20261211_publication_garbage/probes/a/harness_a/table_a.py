import sys,re
cfgs=["1000 gui+churn 0.5 c20","1000 gui+churn 0.8 c20","1000 gui+churn 0.5 c100","1000 gui+churn 0.8 c100",
      "250 gui+churn 0.5 c20","250 gui+churn 0.8 c20","250 gui+churn 0.5 c100","250 gui+churn 0.8 c100",
      "1000 none 0.5","1000 gui small 0.5","250 gui small 0.5"]
keys=["B_per_frame","gcs","full","late_p999_us","late_max_us","late_over_tol","overruns","reanchors","pause_p50_ms","pause_max_ms","sched","sched_max_ms","forced","in_frame","wait_avg_us"]
NV=int(sys.argv[2]) if len(sys.argv)>2 else 4
lines=[l for l in open(sys.argv[1]) if l.startswith("RESULT")]
print("| config | variant | "+" | ".join(keys)+" |"); print("|"+"---|"*(len(keys)+2))
for i,l in enumerate(lines):
    d=dict(re.findall(r"(\w+)=(\S+)",l))
    print("| %s | %s | "%(cfgs[i//NV] if i//NV<len(cfgs) else "?", d.get("label"))+" | ".join(d.get(k,"-") for k in keys)+" |")
