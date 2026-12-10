import numpy as np
from pathsim import Simulation, Connection
from pathsim.blocks import ODE, Constant
from pathsim.solvers import RK4
import bench_pathsim as b
p = ODE(lambda x, u, t: np.array([x[1], -4*x[0] - 1.2*x[1] + u[0]]), np.zeros(2)); c, r = b.SampledPI(3.0, 2.0, 1/50), Constant(1.0)
s = Simulation([p, c, r], [Connection(r, c[0]), Connection(p[0], c[1]), Connection(c, p)], dt=1e-3, Solver=RK4, log=False); s.run(1.0); print(p.engine.state)
