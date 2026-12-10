"""Benchmarks for PathSim: loops, hybrid, large state, stiff. Best of three runs."""
import time, sys
import numpy as np, scipy, pathsim
from pathsim import Simulation, Connection
from pathsim.blocks import DynamicalSystem, Amplifier, Adder, Constant, ODE, Block
from pathsim.events import Schedule
from pathsim.solvers import RK4, RKBS32, ESDIRK43, ESDIRK32, GEAR52A

w, z, k, r = 2.0, 0.1, 4.0, 0.7

def loops(N):
    ref = Constant(r); blocks, conns, plants = [ref], [], []
    for _ in range(N):
        p = DynamicalSystem(
            func_dyn=lambda x, u, t: np.array([x[1], -w**2*x[0] - 2*z*w*x[1] + u[0]]),
            func_alg=lambda x, u, t: np.array([x[0]]), initial_value=np.zeros(2))
        c, s = Amplifier(k), Adder("+-")
        blocks += [p, c, s]; plants.append(p)
        conns += [Connection(ref, s[0]), Connection(p, s[1]), Connection(s, c), Connection(c, p)]
    return blocks, conns, plants

def exact(t):
    from scipy.linalg import expm, solve
    A = np.array([[0., 1.], [-w**2 - k, -2*z*w]]); b = np.array([0., k*r])
    c = solve(A, b); return expm(A*t) @ c - c

def best(f, n=3):
    out = []
    for _ in range(n): out.append(f())
    return min(out, key=lambda o: o[0])

def bench_loops(N, T):
    def go():
        t0 = time.perf_counter()
        b, c, p = loops(N); sim = Simulation(b, c, dt=1e-3, Solver=RK4, log=False)
        t1 = time.perf_counter(); sim.run(T); t2 = time.perf_counter()
        return (t2-t1, t1-t0, np.abs(p[0].engine.state - exact(sim.time)).max(), sim.time)
    run, setup, err, tend = best(go); n = round(T/1e-3)
    print(f"loops N={N:4d} blocks={3*N+1:4d} setup={1e3*setup:7.2f} ms  per-step={1e6*run/n:9.1f} us  "
          f"per-block-step={1e6*run/n/(3*N+1):6.2f} us  x-realtime={T/run:7.2f}  err={err:.1e} t_end={tend!r}")

class SampledPI(Block):
    """The README's discrete PI as a PathSim block with a Schedule event."""
    def __init__(self, kp, ki, T):
        super().__init__(); self.s = 0.0
        def tick(t):
            e = self.inputs[0] - self.inputs[1]
            self.outputs[0] = kp*e + self.s; self.s += ki*T*e
        self.events = [Schedule(t_start=0, t_period=T, func_act=tick)]
    def __len__(self): return 0

def bench_hybrid():
    def go():
        p = ODE(lambda x, u, t: np.array([x[1], -4*x[0] - 2*.3*2*x[1] + u[0]]), np.zeros(2))
        c, ref = SampledPI(3.0, 2.0, 1/50), Constant(1.0)
        sim = Simulation([p, c, ref], [Connection(ref, c[0]), Connection(p[0], c[1]), Connection(c, p)],
                         dt=1e-3, Solver=RK4, log=False)
        t = time.perf_counter(); sim.run(10.0); return (time.perf_counter()-t, p.engine.state.copy())
    run, x = best(go); print(f"hybrid README loop: per-step={1e6*run/1e4:7.1f} us  x(10)={x}")

def bench_heat(n, steps=2000):
    def rhs(x, u, t):
        d = np.empty_like(x); d[1:-1] = x[2:] - 2*x[1:-1] + x[:-2]
        d[0] = x[1] - 2*x[0] + 1.0; d[-1] = x[-2] - 2*x[-1]; return d
    def go():
        o = ODE(rhs, np.zeros(n)); t0 = time.perf_counter()
        sim = Simulation([o], [], dt=0.1, Solver=RK4, log=False)
        t1 = time.perf_counter(); sim.run(0.1*steps); return (time.perf_counter()-t1, o.engine.state.copy())
    run, x = best(go); print(f"heat n={n:5d}: per-step={1e6*run/steps:8.1f} us  x[0]={x[0]:.10f}")

def bench_vdp(Solver, rtol, atol, T=2000.0, mu=1000.0):
    from scipy.integrate import solve_ivp
    f = lambda t, x: [x[1], mu*(1-x[0]**2)*x[1] - x[0]]
    J = lambda x, u, t: np.array([[0., 1.], [-2*mu*x[0]*x[1]-1, mu*(1-x[0]**2)]])
    tr = 0.5*T
    sol = solve_ivp(f, (0, tr), [2., 0.], method="Radau", rtol=1e-11, atol=1e-13)
    def go():
        o = ODE(lambda x, u, t: np.array(f(t, x)), np.array([2., 0.]), jac=J)
        sim = Simulation([o], [], dt=1e-3, Solver=Solver, log=False,
                         tolerance_lte_rel=rtol, tolerance_lte_abs=atol)
        t = time.perf_counter(); sim.run(T/2); e = time.perf_counter()-t
        xh = o.engine.state.copy(); t = time.perf_counter(); st = sim.run(T/2)
        return (e + time.perf_counter()-t, abs(xh[0]-sol.y[0, -1]), st)
    run, err, st = best(go, 1)
    print(f"vdp mu={mu:g} T={T:g} {Solver.__name__}: {run:7.2f} s  |x1(T/2)-ref|={err:.1e}")

if __name__ == "__main__":
    print("python", sys.version.split()[0], "numpy", np.__version__, "pathsim", pathsim.__version__)
    bench_loops(1, 10.0); bench_loops(10, 5.0); bench_loops(100, 1.0)
    bench_hybrid()
    for n in (10, 100, 400, 2000): bench_heat(n)
    for S_ in (ESDIRK43, ESDIRK32, GEAR52A): bench_vdp(S_, 1e-4, 1e-6)
