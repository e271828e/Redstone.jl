"""Robertson (stiff), a stiff two-block loop (issue 273), deterministic run+run and checkpoint, energy at dt = 0.01."""
import warnings; warnings.filterwarnings("ignore")
import time, tempfile, os, numpy as np
from pathsim import Simulation, Connection
from pathsim.blocks import *
from pathsim.events import ZeroCrossingDown
from pathsim.solvers import *
def rob(x,u,t): return np.array([-.04*x[0]+1e4*x[1]*x[2], .04*x[0]-1e4*x[1]*x[2]-3e7*x[1]**2, 3e7*x[1]**2])
def jac(x,u,t): return np.array([[-.04,1e4*x[2],1e4*x[1]],[.04,-1e4*x[2]-6e7*x[1],-1e4*x[1]],[0,6e7*x[1],0]])
from scipy.integrate import solve_ivp
for T in (40.0, 1000.0, 1e4):
    ref = solve_ivp(lambda t,x: rob(x,0,t),(0,T),[1.,0,0],method="Radau",rtol=1e-11,atol=1e-14).y[:,-1]
    for S_ in (ESDIRK43, GEAR52A):
        o=ODE(rob,np.array([1.,0,0]),jac=jac); sim=Simulation([o],[],dt=1e-4,Solver=S_,log=False,tolerance_lte_rel=1e-4,tolerance_lte_abs=1e-8)
        t=time.perf_counter(); sim.run(T); e=time.perf_counter()-t
        print(f"robertson T={T:g} {S_.__name__}: {e:.3f} s rel err {abs(o.engine.state[0]/ref[0]-1):.1e}  ref {ref[0]!r}")
for S_ in (RKCK54, ESDIRK43, GEAR52A):
    src,add,pid,pt1=StepSource(1.0,1.0),Adder("+-"),PID(1.0,.5,.1),PT1(1.0,.5)
    sim=Simulation([src,add,pid,pt1],[Connection(src,add[0]),Connection(add,pid),Connection(pid,pt1),Connection(pt1,add[1])],dt=.01,Solver=S_,log=False)
    t=time.perf_counter(); sim.run(5); print("PID loop", S_.__name__, f"{time.perf_counter()-t:.3f} s")
def mk():
    p=ODE(lambda x,u,t: np.array([x[1],-x[0]-x[0]**3]),np.array([1.,0.])); return Simulation([p],[],dt=.01,Solver=RK4,log=False),p
a,pa=mk(); a.run(2.0); b,pb=mk(); b.run(1.0); d=tempfile.mkdtemp(); b.save_checkpoint(d+"/c"); c,pc=mk(); c.load_checkpoint(d+"/c"); b.run(1.0); c.run(1.0)
print("deterministic: run", pa.engine.state, "run+run equal", np.array_equal(pa.engine.state,pb.engine.state), "restored equal", np.array_equal(pa.engine.state,pc.engine.state))
for S_,ad,dt in ((SSPRK22,False,.01),(RK4,False,.01),(RKDP54,True,.01)):
    v,x,g_=Integrator(0.0),Integrator(1.0),Constant(-9.81)
    def act(t): x.engine.set(abs(x.engine.state)); v.engine.set(-v.engine.state)
    e=ZeroCrossingDown(lambda t: float(np.ravel(x.engine.state)[0]),act)
    sim=Simulation([v,x,g_],[Connection(g_,v),Connection(v,x)],events=[e],dt=dt,Solver=S_,log=False); sim.run(5.0,adaptive=ad)
    print("bounce",S_.__name__,"dt",dt,"energy/initial",(0.5*float(np.ravel(v.engine.state)[0])**2+9.81*float(np.ravel(x.engine.state)[0]))/9.81, "n", len(e))
s=SSPRK22; import inspect; print("default solver:", inspect.signature(Simulation.__init__).parameters["Solver"].default.__name__)
