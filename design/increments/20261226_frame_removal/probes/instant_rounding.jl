# The worst miss of common ways to write the instant t0 + k*dt from the `Float64` nearest it,
# in ulps of max(|t|, |t0|), and the same for ticks of 0.1 s written as k*0.1 and as a sum.
# From the repo's root: julia --startup-file=no <this file>
const DTS = [1//1000, 1//400, 1//300, 1//100, 1//60, 1//50, 1//30, 1//10, 3//10, 7//10, 1//3, 1//7, 13//100]
const T0S = Rational{BigInt}[0, 1//10, -3//10, 5, 12345//10, -1000001//10, big(1798000000)+1//10]
near(x) = Float64(x)
worst = Dict{String,Tuple{Float64,Any}}()
for dt in DTS, t0 in T0S, k in (1:3000)
    e = t0 + k * dt; ex = near(e); u = eps(max(abs(ex), abs(near(t0))))
    f, o = Float64(dt), near(t0); inv = Float64(1 / dt)
    forms = ["t0 + k*dt" => o + k * f, "t0 + k/rate" => o + k / inv, "(k-1)*dt + dt + t0" => (k - 1) * f + f + o,
             "clock + n*dt" => near(t0 + (k ÷ 2) * dt) + (k - k ÷ 2) * f, "k*dt - |t0| form" => k * f - (-o),
             "60*(k*dt/60)" => o + 60 * (k * f / 60)]
    for (n, v) in forms
        d = Float64(abs(big(v) - big(ex))) / u
        d > get(worst, n, (-1.0,))[1] && (worst[n] = (d, (dt, Float64(t0), k)))
    end
end
for (n, w) in sort(collect(worst)); println(rpad(n, 22), w[1], " ulps  at ", w[2]); end
ticks = [Float64(k//10) for k in 1:1200]
miss(v) = (count(v .!= ticks), maximum(abs.(v .- ticks) ./ eps.(ticks)))
println("k*0.1, k to 1200: (off, worst ulps) ", miss([k * 0.1 for k in 1:1200]))
println("0.1:0.1:120                         ", miss(collect(0.1:0.1:120)))
println("t += 0.1                            ", miss(let t = 0.0; [t += 0.1 for _ in 1:1200] end))
