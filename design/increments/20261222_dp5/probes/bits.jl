# A hash of the dense output of the three older methods over random stages, one line a method.
using Redstone, Random
import Redstone: RK4, Heun, BS3, bind_stepper, dense!
for A in (RK4(), Heun(), BS3())
    rng = Xoshiro(7); s = bind_stepper(A, Float64, 9); h = UInt(0)
    for _ in 1:2000
        rand!(rng, s.x₀); foreach(k -> rand!(rng, k), s.k); rand!(rng, s.xnext); x̂ = zeros(9)
        dense!(s, x̂, rand(rng, 9), rand(rng), rand(rng)); h = hash(reinterpret(UInt64, x̂), h)
    end
    println(nameof(typeof(A)), " ", h)
end
