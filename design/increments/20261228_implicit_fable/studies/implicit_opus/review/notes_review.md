# Review notes, implicit_opus
- [no Julia] read all; coefficients equal OrdinaryDiffEqRosenbrock's; dense accurate in stiff runs (mid.py).
- Leads: (a) ForwardDiff not nansafe -> one sqrt(0) drops the whole ROW, spec/docstring say "the coupling"; p1_rows.jl.
  (b) log D-594 "SDIRK cost less only ... 40 states" false in results.txt (loop, motor, hires at 1e-2). (c) weight 4 per pass vs D-595's 4-10: at 10 Radau/KenCarp4 win 1e-3, Radau 1e-4.
  (d) stale: step_walkthrough:648, ServiceDual docstring + spec 17253/6256, spec 13.4 phase list, "names the attempt as" vs _phase_text. (e) _compile_chunks! compiles projections at Dual for nothing.
  (f) results.txt mid rows contradict dense accuracy (calck off).
- [Julia] p1 CONFIRMED: planar sqrt at 0: Rodas5P 2 -> 49874 steps (DP5 30235), 325 ms vs DP5 146; 1e-9 off zero: 2 steps.
- p1b (4 trees in scratch/): base row lost -> ~99754 steps over 2 s vs DP5 60484; fd, shift, nansafe all cure it (3 steps). fd/shift THROW DomainError at an edge (sqrt(1-x) held at x=1) where base and DP5 run; nansafe fine. series() counts cap at 65536 (log_max): count by latest().boundary.
- p4: errors in pass framed well; stateless Float64-only comp refused under Rodas5P (documented).
- p8 pinned: error keeps tolerance; steps FAR more than an explicit method (mu=1, 1e-6: 17067 vs DP5 195).
- p8 order: global 4.97..4.99, embedded/dense local slope ->5 (order 4), J=0 global order 2.0. p2 copies ok all leaf kinds both scalars; p3 ok. own sqrt method cures sqrt not norm.
- cures: nansafe +30% on a dense 13-state Jacobian (0.49->0.63 us), +3% chain 40; implicit/linearize/trim pass under it (882). It is an env preference: Base.get_preferences reads the load path only, Redstone cannot ship it. norm(SVector) at 0 gives NaN *value*.
- running mutants (locked), then docs battery, tools, Documenter, first_session, gate.
- docs build ok (exit 0), battery ok, comment_check: implicit.jl:189 5 lines; roster: Rodas5P summary 20 words. p5: ~+1.1 s compile per 24 new types vs DP5 (loaded machine), projections 168 of 714 ms unused.
- mutants: 10 caught, 8 survived (2 leaf offset, tag, 2 finite test, pivot partials, chunk size, time term)
- survivors judged: 2 leaf ones real gaps (p2 catches both); finite tests equivalent (0*Inf spreads through _solve!), tag equal results, others acceptable. next: first_session, gate
