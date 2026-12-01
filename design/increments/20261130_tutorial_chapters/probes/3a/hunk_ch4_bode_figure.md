Alternative for loop.md, "The margins from `A` and `B`": a Bode figure after the margins block.
Rejected in the page (see the report): the numbers carry the claim, and it adds a third figure.
Probe: p05_bode.jl, figure p05_bode.png. Insert after the margins block:

TODO-PROSE: (a) The loop's frequency response, one claim: the gain falls through 1 at 7.38 rad/s with the phase 38.7° above −180°, and the phase never reaches −180°. Drawn with plain `lines` (R21). (b) No number beyond the margins block. (c) None.

```@example loop
fig = Figure()
ax_gain = Axis(fig[1, 1]; ylabel = "|L| (dB)", xscale = log10)
ax_phase = Axis(fig[2, 1]; ylabel = "∠L (°)", xlabel = "ω (rad/s)", xscale = log10)
lines!(ax_gain, ω, 20log10.(abs.(L.(im .* ω))); color = :black)
lines!(ax_phase, ω, rad2deg.(angle.(L.(im .* ω))); color = :black)
hlines!(ax_gain, 0.0; color = :gray, linestyle = :dash)
hlines!(ax_phase, -180.0; color = :gray, linestyle = :dash)
vlines!(ax_gain, ω_c; color = :gray, linestyle = :dot)
vlines!(ax_phase, ω_c; color = :gray, linestyle = :dot)
linkxaxes!(ax_gain, ax_phase)
hidexdecorations!(ax_gain; grid = false)
fig
```

The page's `using CairoMakie` moves up from the step's figure to this block.
