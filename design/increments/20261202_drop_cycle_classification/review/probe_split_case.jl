# F1 probe: §5.4's split case. `c`'s stage 2 uses `b` (for `q`) but does not
# route `b` to `p`, the port the loop leaves by. The loop is artificial by §5.4's
# test, and splitting `c` is §5.4's remedy, yet no member satisfies the message's
# condition "a member's stage 2 does not use its input on the loop".
using Redstone
import Redstone: AbstractComponent, x_init, u_types, y_types, y_direct, Group, build, diagnostics, message

struct TwoWay <: AbstractComponent end
x_init(::TwoWay) = nothing
u_types(::TwoWay) = (a = Float64, b = Float64)
y_types(::TwoWay) = (p = Float64, q = Float64)
y_direct(::TwoWay, (; u)) = (p = 2u.a, q = 3u.b)

struct Half <: AbstractComponent end
x_init(::Half) = nothing
u_types(::Half) = (e = Float64,)
y_types(::Half) = (out = Float64,)
y_direct(::Half, (; u)) = (out = 0.5u.e,)

model = Group((c = TwoWay(), g = Half());
              local_wires = ("c/p" => "g/e", "g/out" => "c/b"),
              input_wires = "a" => "c/a", output_wires = "c/q" => "q")
err = try build(model); nothing catch e; e end
d = only(diagnostics(err))
println(typeof(d), " members=", d.members, " wires=", d.wires)
println(message(d))
# `c`'s stage 2 uses `b`: evaluate it with b perturbed and see `q` move.
println("q at b=1: ", y_direct(TwoWay(), (; u = (a = 1.0, b = 1.0))).q,
        "  q at b=2: ", y_direct(TwoWay(), (; u = (a = 1.0, b = 2.0))).q,
        "  p at b=1: ", y_direct(TwoWay(), (; u = (a = 1.0, b = 1.0))).p,
        "  p at b=2: ", y_direct(TwoWay(), (; u = (a = 1.0, b = 2.0))).p)
