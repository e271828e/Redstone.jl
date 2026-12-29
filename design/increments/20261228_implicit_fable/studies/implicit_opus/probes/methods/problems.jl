# Stiff problems as plain in-place functions. Each is (name, f!, u0, tspan, abstol scale, ticks)
# `ticks` is a period at which a held input changes, or nothing.
module Problems
export PROBLEMS
struct P; name; f!; u0; tspan; atol; tick; upd!; p0; end
P(name, f!, u0, tspan, atol) = P(name, f!, u0, tspan, atol, nothing, nothing, [0.0])

vdp!(du,u,p,t) = (du[1]=u[2]; du[2]=1e6*((1-u[1]^2)*u[2]-u[1]); nothing)
rob!(du,u,p,t) = (du[1]=-0.04u[1]+1e4u[2]*u[3]; du[2]=0.04u[1]-1e4u[2]*u[3]-3e7u[2]^2; du[3]=3e7u[2]^2; nothing)
function hires!(du,y,p,t)
    du[1] = -1.71y[1]+0.43y[2]+8.32y[3]+0.0007
    du[2] = 1.71y[1]-8.75y[2]
    du[3] = -10.03y[3]+0.43y[4]+0.035y[5]
    du[4] = 8.32y[2]+1.71y[3]-1.12y[4]
    du[5] = -1.745y[5]+0.43y[6]+0.43y[7]
    du[6] = -280.0y[6]*y[8]+0.69y[4]+1.71y[5]-0.43y[6]+0.69y[7]
    du[7] = 280.0y[6]*y[8]-1.81y[7]
    du[8] = -du[7]; nothing
end
# fast actuator (pole -1e4) and sensor (-3e3) closing a loop on a lightly damped plant, driven by a sine
function loop!(du,u,p,t)
    r = sin(2t)
    du[1] = u[2]; du[2] = -4u[1]-0.4u[2]+4u[3]
    du[3] = 1e4*(2*(r-u[4])-0.5u[2]-u[3])
    du[4] = 3e3*(u[1]-u[4]); nothing
end
# oleo strut and tyre: sprung mass, light unsprung mass, contact kink, quadratic damping
function gear!(du,u,p,t)
    zs,vs,zu,vu = u
    s = zu - zs + 1.0                 # strut compression
    sd = vu - vs
    Fs = s > 0 ? 2.0e5*s + 6e4*sd*abs(sd) + 2e4*sd : 0.0
    d = 0.3 - zu                        # tyre deflection
    Ft = d > 0 ? max(0.0, 2e6*d - 2e4*vu) : 0.0
    du[1]=vs; du[2]=-9.81+Fs/2000; du[3]=vu; du[4]=-9.81+(Ft-Fs)/5; nothing
end
# DC motor with a fast winding, stiff friction and a flexible shaft
function motor!(du,u,p,t)
    i,w1,th,w2 = u
    V = 24*sin(3t)
    du[1]=(V-0.5i-0.05w1)/2e-5
    Tsh = 50th+0.01(w1-w2)
    du[2]=(0.05i-Tsh-0.02*tanh(w1/0.01))/1e-4
    du[3]=w1-w2
    du[4]=(Tsh-1e-3w2)/1e-2; nothing
end
# 1-D heat with radiation at the end, N = 40
function heat!(du,u,p,t)
    N=length(u); k=2000.0
    q = 5e3*(1+sin(0.5t))
    @inbounds for i in 1:N
        l = i==1 ? u[1] : u[i-1]; r = i==N ? u[N] : u[i+1]
        du[i] = k*(l-2u[i]+r)
    end
    du[1] += q; du[N] -= 5.67e-8*50*(u[N]^4-250.0^4); nothing
end
# a lightly damped flexible mode at 60 rad/s beside a stiff actuator, sine force
function flex!(du,u,p,t)
    du[1]=u[2]; du[2]=-3600u[1]-1.2u[2]+100u[3]
    du[3]=2e4*(sin(t)+0.2*sin(20t)-u[3]); nothing
end
# the motor under a sampled PI command at 100 Hz
function motortick!(du,u,p,t)
    i,w1,th,w2 = u
    du[1]=(p[1]-0.5i-0.05w1)/2e-5
    Tsh = 50th+0.01(w1-w2)
    du[2]=(0.05i-Tsh-0.02*tanh(w1/0.01))/1e-4
    du[3]=w1-w2
    du[4]=(Tsh-1e-3w2)/1e-2; nothing
end
updmotor!(p,u,t) = (e = 20*sign(sin(3t+0.1)) - u[4]; p[2] += 0.01*e; p[1] = clamp(0.5*e+p[2],-24,24); nothing)
# heat with a thermostat sampled at 1 Hz
function heattick!(du,u,p,t)
    N=length(u); k=2000.0
    @inbounds for i in 1:N
        l = i==1 ? u[1] : u[i-1]; r = i==N ? u[N] : u[i+1]
        du[i] = k*(l-2u[i]+r)
    end
    du[1] += p[1]; du[N] -= 5.67e-8*50*(u[N]^4-250.0^4); nothing
end
updheat!(p,u,t) = (p[1] = clamp(200*(320+20sin(0.2t)-u[20]),0,2e4); nothing)
# kinked table (linear interpolation) in a stiff loop
const G = collect(range(-2,2;length=17)); const V = tanh.(2 .* G) .+ 0.1 .* sin.(7 .* G)
tab(x) = (x=clamp(x,-1.999,1.999); k=floor(Int,(x+2)/0.25)+1; V[k]+(x-G[k])*(V[k+1]-V[k])/0.25)
function table!(du,u,p,t)
    du[1]=u[2]; du[2]=-tab(u[1])*9-0.3u[2]+u[3]
    du[3]=5e3*(2sin(1.3t)-0.5u[2]-u[3]-0.2*tab(u[3]/2)); nothing
end
const PROBLEMS = [
 P("vdp1e6", vdp!, [2.0,0.0], (0.0,2.0), 1e-3),
 P("robertson", rob!, [1.0,0,0], (0.0,1e5), 1e-5),
 P("hires", hires!, [1.0,0,0,0,0,0,0,0.0057], (0.0,321.8122), 1e-4),
 P("loop", loop!, [0.0,0,0,0], (0.0,10.0), 1.0),
 P("gear", gear!, [1.6,-3.0,0.6,-3.0], (0.0,2.0), 1.0),
 P("motor", motor!, [0.0,0,0,0], (0.0,4.0), 1.0),
 P("heat40", heat!, fill(300.0,40), (0.0,20.0), 1.0),
 P("flex", flex!, [0.0,0,0], (0.0,5.0), 1.0),
 P("table", table!, [0.5,0,0], (0.0,10.0), 1.0),
 P("motortick", motortick!, [0.0,0,0,0], (0.0,4.0), 1.0, 0.01, updmotor!, [0.0,0.0]),
 P("heattick", heattick!, fill(300.0,40), (0.0,20.0), 1.0, 1.0, updheat!, [0.0]),
]
end
