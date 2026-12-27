S='/Users/miguel/.julia/dev/Redstone.jl-worktrees/clock_limit_scratch/variants/'
RANGE=[("""        clock, frame = model.exec.clock, model.deployment.lattice.frame
        # before the drain, and widened, since the caller's `k` is unchecked
        widemul(k, frame) ≤ clock.last_position ||
            _refuse_boundary(model, :range, _exact_instant(clock, widemul(k, frame)))
""","")]
TIES=[("""        clock.t < t_to ||
            _refuse_boundary(model, :resolution, _exact_instant(clock, origin + target))
""",""),("""                t < t_end || _refuse_boundary(model, :resolution,
                    _exact_instant(clock, origin + position, i, units, steps))
""",""),("""                t < t_end || _refuse_boundary(model, :resolution, _exact_sum(t, h))
""","")]
CLOCK=[("        spanned = false\n        while !spanned\n","        while clock.t != t_to\n"),
("""                # never by the clock, which an earlier step can round onto `t_to`,
                # and the ties of the steps after it would pass unseen
                ends_span = i == steps
""",""),("                ends_span = t_end == t_to\n",""),
("(i += 1; spanned = ends_span)","(i += 1)"),("is_due && spanned ? due","is_due && clock.t == t_to ? due")]
for v,edits in dict(by_clock=CLOCK,no_ties=TIES,no_range=RANGE,none=CLOCK+TIES+RANGE).items():
    p=S+v+'/src/frame.jl'; s=open(p).read()
    for a,b in edits:
        assert s.count(a)==1,(v,a); s=s.replace(a,b)
    open(p,'w').write(s)
