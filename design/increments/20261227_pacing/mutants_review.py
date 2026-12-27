# The cold reviewer's faults in the pacing increment.
CONTROL, SIM = "src/control.jl", "src/sim.jl"
D = ["devices"]
YI = "const DEVICE_YIELD_INTERVAL_NS = 1_000_000\n"
MUTANTS = [
    # the yields
    dict(name="device_interval_4_ms", tests=D, edits=[(SIM, YI, "const DEVICE_YIELD_INTERVAL_NS = 4_000_000\n")]),
    dict(name="device_interval_half", tests=D, edits=[(SIM, YI, "const DEVICE_YIELD_INTERVAL_NS = 500_000\n")]),
    dict(name="no_devices_interval_60_ms", tests=D, edits=[(SIM, "const YIELD_INTERVAL_NS = 10_000_000\n", "const YIELD_INTERVAL_NS = 60_000_000\n")]),
    dict(name="last_yield_never_moves", tests=D, edits=[(SIM, "            yield()\n            last_yield = time_ns()\n", "            yield()\n")]),
    dict(name="last_yield_moves_every_top", tests=D, edits=[(SIM, "            last_yield = time_ns()\n        end\n", "        end\n        last_yield = time_ns()\n")]),
    dict(name="yield_after_the_wait", tests=D, edits=[
        (SIM, "        if time_ns() - last_yield ≥ yield_interval\n            yield()\n            last_yield = time_ns()\n        end\n", ""),
        (SIM, "            wait_deadline!(control, pacer, _loop_writer(plane).diag, _seconds(clock.t), rostered)\n",
              "            wait_deadline!(control, pacer, _loop_writer(plane).diag, _seconds(clock.t), rostered)\n        if time_ns() - last_yield ≥ yield_interval\n            yield()\n            last_yield = time_ns()\n        end\n")]),
    # the anchors
    dict(name="unpause_keeps_the_anchor", tests=D, edits=[(SIM, "pacer === nothing || !parked || isinf(pacer.pace) ||", "true ||")]),
    dict(name="pace_change_keeps_old_pace", tests=D, edits=[(CONTROL, "reanchor!(pacer, t, p, _wall_now())", "reanchor!(pacer, t, pacer.pace, _wall_now())")]),
    dict(name="first_anchor_at_zero", tests=D, edits=[(SIM, "        anchor!(pacer, _seconds(clock.t), (@atomic control.pace), _wall_now())\n    while", "        anchor!(pacer, 0.0, (@atomic control.pace), _wall_now())\n    while")]),
    dict(name="reanchor_forgets_the_debt", tests=D, edits=[(CONTROL, "    pacer.forgiven += pacer.debt\n", "")]),
    dict(name="reanchor_at_the_deadline", tests=D, edits=[(CONTROL, "reanchor!(pacer, t, pacer.pace, now)", "reanchor!(pacer, t, pacer.pace, deadline)")]),
    # the bookkeeping
    dict(name="peak_is_the_last_debt", tests=D, edits=[(CONTROL, "pacer.peak_debt = max(pacer.peak_debt, debt)", "pacer.peak_debt = debt")]),
    dict(name="miss_opens_burst_now", tests=D, edits=[(CONTROL, "        pacer.τ_burst = deadline\n        if debt", "        pacer.τ_burst = now\n        if debt")]),
    dict(name="slack_a_twentieth", tests=D, edits=[(CONTROL, "0.999 * pacer.lead", "0.95 * pacer.lead")]),
    dict(name="forgiveness_without_warning", tests=D, edits=[(CONTROL, "            report_cell!(loop_diag, DebtReanchor(debt, t, now))\n", "")]),
    dict(name="debt_kept_through_a_burst", tests=D, edits=[(CONTROL, "    pacer.debt = 0.0\n    # The slack", "    deadline - pacer.τ_burst ≥ 0.999 * pacer.lead && (pacer.debt = 0.0)\n    # The slack")]),
    # the wait
    dict(name="no_spin", tests=D, edits=[(CONTROL, "while _wall_now() < deadline ", "while false ")]),
    dict(name="no_sleep", tests=D, edits=[(CONTROL, "        sleep(remaining) ", "        nothing ")]),
    dict(name="margin_ignored", tests=D, edits=[(CONTROL, "deadline - (@atomic control.margin) - now", "deadline - now")]),
    dict(name="waits_not_counted_in_a_burst_end", tests=D, edits=[(CONTROL, "    pacer.waited += _wall_now() - now\n", "    pacer.waited += deadline - pacer.τ_anchor\n")]),
    # the keyword
    dict(name="lead_refusal_names_margin", tests=D + ["diagnostics"], edits=[(SIM, "refuse(_out_of_range(:run!, :lead, lead,", "refuse(_out_of_range(:run!, :margin, lead,")]),
]
