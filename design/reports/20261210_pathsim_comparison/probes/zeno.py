"""Ball with restitution 0.5 from 1 m: it rests after 1.354 s. The handler of PathSim's own example, abs(x)."""
import warnings; warnings.filterwarnings("ignore")
import numpy as np
from pathsim import Simulation, Connection
from pathsim.blocks import Integrator, Constant
from pathsim.events import ZeroCrossing, ZeroCrossingDown
from pathsim.solvers import RK4, RKBS32, RKDP54
for S_, ad in ((RK4, False), (RKBS32, True), (RKDP54, True)):
    for Ev in (ZeroCrossing, ZeroCrossingDown):
        v, x, g_ = Integrator(0.0), Integrator(1.0), Constant(-9.81)
        e = Ev(lambda t: float(np.ravel(x.engine.state)[0]), lambda t: (x.engine.set(abs(x.engine.state)), v.engine.set(-0.5*v.engine.state)))
        sim = Simulation([v,x,g_],[Connection(g_,v),Connection(v,x)],events=[e],dt=.01,Solver=S_,log=False)
        import time; t0=time.perf_counter()
        for _ in sim._run_loop(5.0, False, ad):
            if time.perf_counter()-t0 > 60: print("stopped after 60 s at t", sim.time); break
        print(S_.__name__, Ev.__name__, "x(5) =", x.engine.state, "bounces", len(e))
