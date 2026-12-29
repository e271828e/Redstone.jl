import Redstone: StateEvent, Absolute, m_init, state_events
struct Motor <: AbstractComponent; L::Float64; end
Redstone.x_init(::Motor) = (i=0.0, w1=0.0, th=0.0, w2=0.0)
Redstone.m_init(::Motor) = (count=0,)
Redstone.u_types(::Motor) = (V=Float64,)
Redstone.y_types(::Motor) = (w=Float64, i=Float64)
Redstone.y_state(::Motor, (; x)) = (w=x.w2, i=x.i)
function Redstone.x_deriv(c::Motor, (; x, u))
    Tsh = 50x.th + 0.01(x.w1-x.w2)
    (i=(u.V-0.5x.i-0.05x.w1)/c.L, w1=(0.05x.i-Tsh-0.02tanh(x.w1/0.01))/1e-4, th=x.w1-x.w2, w2=(Tsh-1e-3x.w2)/1e-2)
end
Redstone.state_events(::Motor) = (up = StateEvent((c,(;x))->x.w2-5.0, (c,(;m))->(m=(count=m.count+1,),); localized=true),)
loop(; freeze=false) = freeze ? Group((ref=Library.Step(t_step=0.3, after=10.0), pid=Library.DiscretePID(Kp=0.5,Ki=5.0,Tt=0.1,u_min=-24.0,u_max=24.0), hold=Library.Freeze{Float64}(), lag=Library.FirstOrderLag(τ=1e-4), m=Motor(2e-5));
    local_wires=("ref/y"=>"pid/r","m/w"=>"pid/y","pid/u"=>"lag/u","lag/y"=>"hold/u","hold/y"=>"m/V"), sample_times=(pid=Absolute(1//50),)) :
  Group((ref=Library.Step(t_step=0.3, after=10.0), pid=Library.DiscretePID(Kp=0.5,Ki=5.0,Tt=0.1,u_min=-24.0,u_max=24.0), sum=Library.SumJunction{Float64,2}(), m=Motor(2e-5));
    local_wires=("ref/y"=>"pid/r","m/w"=>"pid/y","pid/u"=>"sum/in1","sum/y"=>"m/V"), input_wires=("dist"=>"sum/in2",), sample_times=(pid=Absolute(1//50),))
