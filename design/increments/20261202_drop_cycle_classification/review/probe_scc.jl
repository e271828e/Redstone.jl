# Two clusters joined by a one-way wire, the downstream one first in flatten
# order: `x ↔ y` is fed by `p ↔ q` through `p/out → x/b`. Each nontrivial SCC
# is one diagnostic (§13.8, D-012), so two diagnostics are expected.
using Redstone
import Redstone: AbstractComponent, x_init, u_types, y_types, y_direct, Group, build, diagnostics

struct Add2 <: AbstractComponent end
x_init(::Add2) = nothing
u_types(::Add2) = (a = Float64, b = Float64)
y_types(::Add2) = (e = Float64,)
y_direct(::Add2, (; u)) = (e = u.a + u.b,)

struct Half <: AbstractComponent end
x_init(::Half) = nothing
u_types(::Half) = (e = Float64,)
y_types(::Half) = (out = Float64,)
y_direct(::Half, (; u)) = (out = 0.5u.e,)

model = Group((x = Add2(), y = Half(), p = Half(), q = Half());
              local_wires = ("x/e" => "y/e", "y/out" => "x/a",
                             "p/out" => "q/e", "q/out" => "p/e", "p/out" => "x/b"))
err = try build(model); nothing catch e; e end
ds = diagnostics(err)
println(length(ds), " diagnostics: ", [(typeof(d).name.name, d.members) for d in ds])
