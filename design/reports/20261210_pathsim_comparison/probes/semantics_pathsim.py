"""PathSim's behaviour on the points the report claims. Each probe stands alone."""
import warnings; warnings.filterwarnings("ignore")
import numpy as np, tempfile, os
from pathsim import Simulation, Connection
from pathsim.blocks import *
from pathsim.blocks import Block
from pathsim.events import ZeroCrossing, ZeroCrossingUp, ZeroCrossingDown, Schedule
from pathsim.solvers import RK4, RKDP54, ESDIRK43

def head(s): print("\n##", s)

head("a. feedthrough by a Jacobian at t = 0: y = x u in the loop u = 1 + y")
for x0 in (0.0, 0.1):
    p = DynamicalSystem(lambda x,u,t: np.array([1.0]), lambda x,u,t: np.array([x[0]*u[0]]), np.array([x0]))
    one, add = Constant(1.0), Adder("++")
    sim = Simulation([p,one,add],[Connection(one,add[0]),Connection(p,add[1]),Connection(add,p)],dt=0.01,Solver=RK4,log=False)
    sim.run(0.5); x = p.engine.state[0]
    print(f"x0={x0}: loops={sim.graph.has_loops} y={p.outputs[0]:.6f} exact={x/(1-x):.6f} u-(1+y)={p.inputs[0]-1-p.outputs[0]:.2e}")

head("b. an event enabled by another event's action")
for S_, ad in ((RK4, False), (RKDP54, True)):
    f = {"on": False}
    A = ZeroCrossing(lambda t: t-1.0, lambda t: f.__setitem__("on", True))
    B = ZeroCrossingUp(lambda t: 1.0 if f["on"] else -1.0)
    c, i = Constant(1.0), Integrator(0.0)
    sim = Simulation([c,i],[Connection(c,i)],events=[A,B],dt=0.01,Solver=S_,log=False); sim.run(3.0, adaptive=ad)
    print(f"{S_.__name__}: A at {list(A)}, B at {list(B)}")

head("c. two sources on one input port")
a, b, g = Constant(1.0), Constant(5.0), Amplifier(1.0)
try:
    sim = Simulation([a,b,g],[Connection(a,g),Connection(b,g)],log=False); sim.run(0.05); print("accepted, output =", g.outputs[0])
except Exception as e: print(type(e).__name__, e)

head("d. unconnected input, out-of-range integer port, misspelled name, block left out")
g = Amplifier(2.0); sim = Simulation([g],[],log=False); sim.run(0.05); print("unconnected input: output =", g.outputs[0])
src, i = Constant(3.0), Integrator(0.0)
try:
    sim = Simulation([src,i],[Connection(src[4], i)],log=False); sim.run(1.0); print("Constant[4] -> Integrator accepted, state =", i.engine.state)
except Exception as e: print("port 4:", type(e).__name__, e)
try: Connection(src["oot"], i)
except Exception as e: print("misspelled:", type(e).__name__, e)
g = Amplifier(2.0); sim = Simulation([src],[Connection(src,g)],log=False); sim.run(0.05); print("block not listed: runs, its output =", g.outputs[0])

head("e. the clock")
for dt, T in ((1e-3, 10.0), (0.1, 1000.0), (1e-3, 100.0)):
    i = Integrator(0.0); c = Constant(1.0)
    ticks = []; ev = Schedule(0, None, 0.02 if dt < .01 else 0.5, lambda t: ticks.append(t))
    sim = Simulation([c,i],[Connection(c,i)],events=[ev],dt=dt,Solver=RK4,log=False); sim.run(T)
    print(f"dt={dt} T={T}: end={sim.time!r} off by {sim.time-T:.2e}, ticks={len(ticks)} expected={round(T/(0.02 if dt<.01 else 0.5))+1}")

head("f. a reader and a reset at one instant, by order in the block list")
class Res(Block):
    def __init__(s):
        super().__init__(); s.engine=None; s.initial_value=0.0
for order in ("reader first", "resetter first"):
    c, i = Constant(1.0), Integrator(0.0); got=[]
    E1 = Schedule(1.0, None, 1.0, lambda t: got.append(float(np.ravel(i.engine.state)[0])))
    E2 = Schedule(1.0, None, 1.0, lambda t: i.engine.set(0.0))
    sim = Simulation([c,i],[Connection(c,i)],events=[E1,E2] if order=="reader first" else [E2,E1],dt=0.01,Solver=RK4,log=False)
    sim.run(3.005); print(order, np.round(got,4))

head("g. steadystate on a PI loop (issue 242)")
ref, err = Constant(1.0), Adder("+-"); ctl = PID(Kp=1.0,Ki=2.0,Kd=0.0,f_max=50)
pl = DynamicalSystem(lambda x,u,t: -x**2+u, lambda x,u,t: x, 1.0, jac_dyn=lambda x,u,t: -2*x)
sim = Simulation([ref,err,ctl,pl],[Connection(ref,err[0]),Connection(pl,err[1]),Connection(err,ctl),Connection(ctl,pl)],dt=0.01,log=False)
try: sim.steadystate(); print("converged, x =", pl.engine.state)
except Exception as e: print(type(e).__name__, str(e).splitlines()[0])

head("h. localization: falling ball, crossing at t* = sqrt(2h/g); Down event")
tstar = np.sqrt(2*1.0/9.81)
for S_, ad, dt in ((RK4, False, 0.01), (RKDP54, True, 0.01), (RKDP54, True, None)):
    v, x, g_ = Integrator(0.0), Integrator(1.0), Constant(-9.81)
    e = ZeroCrossingDown(lambda t: float(np.ravel(x.engine.state)[0]))
    sim = Simulation([v,x,g_],[Connection(g_,v),Connection(v,x)],events=[e],dt=dt,Solver=S_,log=False); sim.run(0.6, adaptive=ad)
    print(f"{S_.__name__} dt={dt} adaptive={ad}: error {list(e)[0]-tstar:.2e} s")
e = ZeroCrossingDown(lambda t: float(np.ravel(x.engine.state)[0]), tolerance=1e-10)
v, x = Integrator(0.0), Integrator(1.0)
sim = Simulation([v,x,g_],[Connection(g_,v),Connection(v,x)],events=[e],dt=.01,Solver=RKDP54,log=False); sim.run(0.6)
print(f"RKDP54 tolerance=1e-10: error {list(e)[0]-tstar:.2e} s")

head("h2. fixed step: the state after a reset, when the crossing is inside the step (bounce, dt = 0.1)")
for S_, ad in ((RK4, False), (RKDP54, True)):
    v, x, g_ = Integrator(0.0), Integrator(1.0), Constant(-9.81)
    def act(t):
        x.engine.set(abs(x.engine.state)); v.engine.set(-v.engine.state)
    e = ZeroCrossingDown(lambda t: float(np.ravel(x.engine.state)[0]), act)
    sim = Simulation([v,x,g_],[Connection(g_,v),Connection(v,x)],events=[e],dt=0.1,Solver=S_,log=False); sim.run(5.0, adaptive=ad)
    E = 0.5*float(np.ravel(v.engine.state)[0])**2 + 9.81*float(np.ravel(x.engine.state)[0])
    print(f"{S_.__name__} adaptive={ad}: bounces={len(e)} energy/initial={E/9.81:.6f}")

head("i. Jacobian accuracy: y' = sin(50 x) + x^3 at x = 0.3")
p = DynamicalSystem(lambda x,u,t: np.sin(50*x)+x**3+u, lambda x,u,t: x, 0.3)
sim = Simulation([p],[],log=False); ss = sim.to_statespace([p[0]],[p[0]])
ex = 50*np.cos(15.0)+3*.09; print("A =", ss.A.ravel()[0], "exact =", ex, "rel err =", abs(ss.A.ravel()[0]/ex-1))

head("j. randomness")
for B in (lambda: RandomNumberGenerator(), lambda: WhiteNoise(seed=3), lambda: WhiteNoise()):
    out=[]
    for _ in range(2):
        n=B(); i=Integrator(0.0); sim=Simulation([n,i],[Connection(n,i)],dt=0.01,Solver=RK4,log=False); sim.run(1.0); out.append(float(np.ravel(i.engine.state)[0]))
    print(type(n).__name__, "two runs equal:", out[0]==out[1])

head("k. checkpoint at t = 1, resume to 2, against an unbroken run")
def mk():
    n=WhiteNoise(seed=3); i=Integrator(0.0); return Simulation([n,i],[Connection(n,i)],dt=0.01,Solver=RK4,log=False), i
s1,i1=mk(); s1.run(2.0)
s2,i2=mk(); s2.run(1.0); d=tempfile.mkdtemp(); s2.save_checkpoint(os.path.join(d,"c"))
s3,i3=mk(); s3.load_checkpoint(os.path.join(d,"c")); s3.run(1.0)
s2.run(1.0)
print("unbroken", i1.engine.state, " run+run", i2.engine.state, " restored", i3.engine.state)

head("l. an algebraic loop u = 1 - 0.5 u")
a=Amplifier(-0.5); ad=Adder("++"); o=Constant(1.0)
sim=Simulation([a,ad,o],[Connection(o,ad[0]),Connection(a,ad[1]),Connection(ad,a)],log=False); sim.run(0.02); print("y =", ad.outputs[0], "exact 2/3")
a=Amplifier(-3.0); sim=Simulation([a,ad:=Adder("++"),o:=Constant(1.0)],[Connection(o,ad[0]),Connection(a,ad[1]),Connection(ad,a)],log=False); sim.run(0.02); print("gain -3: y =", ad.outputs[0], "exact 0.25")

head("m. a nonfinite state")
p=ODE(lambda x,u,t: x**2, np.array([1.0])); sim=Simulation([p],[],dt=0.01,Solver=RK4,log=False); sim.run(2.0); print("x' = x^2 past its pole: state", p.engine.state, "t", sim.time)

head("n. a shape error in a block's function")
p=ODE(lambda x,u,t: np.array([x[1], u[3]]), np.zeros(2))
try: sim=Simulation([p],[],dt=0.01,Solver=RK4,log=False); sim.run(0.1); print("ran", p.engine.state)
except Exception as e: print(type(e).__name__, e)
p=ODE(lambda x,u,t: np.array([x[0]]), np.zeros(2))
try: sim=Simulation([p],[],dt=0.01,Solver=RK4,log=False); sim.run(0.1); print("one derivative for two states: ran", p.engine.state)
except Exception as e: print(type(e).__name__, e)
