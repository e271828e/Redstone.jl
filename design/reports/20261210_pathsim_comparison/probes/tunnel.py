import numpy as np
from pathsim import Simulation, Connection
from pathsim.blocks import Integrator, Constant
from pathsim.events import ZeroCrossingDown
from pathsim.solvers import RK4, RKDP54
for S_, ad in ((RK4, False), (RKDP54, True)):
    v, x, g_ = Integrator(0.0), Integrator(1.0), Constant(-9.81)
    e = ZeroCrossingDown(lambda t: float(np.ravel(x.engine.state)[0]), lambda t: (x.engine.set(0.0), v.engine.set(-0.5*v.engine.state)))
    sim = Simulation([v,x,g_],[Connection(g_,v),Connection(v,x)],events=[e],dt=.01,Solver=S_,log=False); sim.run(5.0, adaptive=ad)
    print("reset to exactly 0:", S_.__name__, "x(5) =", x.engine.state, "bounces", len(e))
