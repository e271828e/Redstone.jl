import sys,re
p=[];mb=[];full=0
for l in sys.stdin:
    m=re.search(r"GC: pause ([0-9.]+)ms\. collected ([0-9.]+)MB\. (\w+)",l)
    if m:
        p.append(float(m.group(1))); mb.append(float(m.group(2)))
        if m.group(3)!="incr": full+=1
    elif l.startswith("RESULT"):
        res=l.rstrip()
        print('PAUSES ms(MB): '+' '.join('%.2f(%d)'%x for x in list(zip(p,mb))[:40]))
        p.sort()
        if p: res+=" pause_n=%d pause_full=%d pause_p50_ms=%.3f pause_max_ms=%.3f"%(len(p),full,p[len(p)//2],p[-1])
        print(res)
    elif l.startswith("LATE"): print(l.rstrip())
    elif not l.startswith("Heap stats") and not l.startswith("heap_size") and l.strip(): print(l.rstrip()[:500])
