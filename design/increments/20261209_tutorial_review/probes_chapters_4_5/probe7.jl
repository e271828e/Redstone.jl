src=read(joinpath(@__DIR__,"probe5.jl"),String); eval(Meta.parseall(src[1:findfirst("for (kq,iq",src)[1]-1]))
pi_controller(Kp, Ki) = (A = [0.0;;], B = [Ki;;], C = [1.0;;], D = Kp)
# (3.9-2): the controller drives the plant, whose D is zero
chain(c, p) = (A = [c.A zero(c.B * p.C); p.B * c.C p.A], B = [c.B; p.B * c.D], C = [zero(c.C) p.C])
# (3.9-7): unity feedback around it
close_loop(l) = (A = l.A - l.B * l.C, B = l.B)
plant = (A = A, B = b)
rate = close_loop(chain(pi_controller(0.4, 1.2), (; plant..., C = [0 0 0 1])))
pitch = close_loop(chain(pi_controller(2.5, 0.5), (; rate..., C = [0 0 0 1 0])))
l=Simulation(hold(0.4,1.2,2.5,0.5);h_max=1//200); init!(l,ic(sol.θ))
t=taps(x=(; θ_int=get_state("θ_ctl",:u_int), q_int=get_state("q_ctl",:u_int), get_state("plant",(:V,:γ,:θ,:q))...), u=(θ_ref=get_input("",:θ_ref),), y=(θ=get_output("plant",:θ),))
c=linearize(l,t); println((maximum(abs,pitch.A-c.A), maximum(abs,pitch.B-c.B)))
println(osc(plant.A)); println(osc(rate.A)); println(osc(pitch.A))
