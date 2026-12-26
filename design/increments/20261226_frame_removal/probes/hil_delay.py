# The delay that a paced loop puts between the plant's output and the input in force, for a
# controller outside it. A timing model and not a Redstone run: a burst of length L drains at its
# start, computes at once and publishes at once. `poll` reads every 1.3 ms, `react` answers the
# newest snapshot of each burst, and "on schedule" holds each output until its own time.
# From the repo's root: python3 <this file>
import math
def lag(L, tc, w=10.0, h=0.001, release="burst", ctrl="poll", Tc=0.0013, T=20.0):
    # burst m starts at wall mL, drains, computes sim [mL,(m+1)L], publishes at once
    N=round(T/h); per=round(L/h); s=c=0.0
    for i in range(N):
        t=(i+0.5)*h; m=i//per; drain=m*L
        if ctrl=="poll":                      # samples every Tc of wall time, its own clock
            k=math.floor((drain-tc)/Tc+1e-9); read=k*Tc
        else:                                 # reacts to the newest snapshot of each burst
            k=math.floor((drain-tc)/L+1e-9); read=k*L
        if release=="burst": data=(math.floor(read/L+1e-9)+1)*L   # newest published, ahead of the wall
        else: data=math.floor(read/h+1e-9)*h                      # snapshot due at that wall time
        u=math.sin(w*data); s+=u*math.sin(w*t); c+=u*math.cos(w*t)
    return -1e3*math.atan2(c,s)/w
print("equivalent delay, ms (controller compute time tc)")
for L in (0.001,0.005,0.010,0.020):
  for tc in (0.003,0.012):
    print(f"L={1e3*L:4.0f} tc={1e3*tc:3.0f} | poll,burst {lag(L,tc):6.2f} | poll,on schedule {lag(L,tc,release='sched'):6.2f} | react,burst {lag(L,tc,ctrl='react'):6.2f}")
