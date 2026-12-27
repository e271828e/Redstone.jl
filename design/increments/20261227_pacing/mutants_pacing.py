# Pacing: the faults that the increment's pins should turn red.

CONTROL, SIM = "src/control.jl", "src/sim.jl"

TEST = "deadline - pacer.τ_burst ≥ 0.999 * pacer.lead"
START = "last_yield = rostered ? zero(UInt64) : time_ns()"

MUTANTS = [
    # --- the bursts ------------------------------------------------------------
    dict(name="lead_from_the_clock", tests=["devices"],
         edits=[(CONTROL, TEST, "deadline - now ≥ 0.999 * pacer.lead")]),
    dict(name="lead_without_slack", tests=["devices"],
         edits=[(CONTROL, TEST, "deadline - pacer.τ_burst ≥ pacer.lead")]),
    dict(name="lead_in_simulated_time", tests=["devices"],
         edits=[(CONTROL, TEST, "deadline - pacer.τ_burst ≥ 0.999 * pacer.lead / pacer.pace")]),
    dict(name="wait_opens_no_burst", tests=["devices"],
         edits=[(CONTROL, "    pacer.τ_burst = deadline\nend\n", "    deadline\nend\n")]),
    dict(name="miss_opens_no_burst", tests=["devices"],
         edits=[(CONTROL, "        pacer.τ_burst = deadline\n        if debt", "        if debt")]),
    dict(name="anchor_opens_no_burst", tests=["devices"],
         edits=[(CONTROL, "pacer.τ_anchor = pacer.τ_burst = now", "pacer.τ_anchor = now")]),
    dict(name="anchor_waits", tests=["devices"],
         edits=[(CONTROL, "    t == pacer.t_anchor && return nothing ", "    false && return nothing ")]),
    # --- the debt --------------------------------------------------------------
    dict(name="debt_limit_low", tests=["devices"],
         edits=[(CONTROL, "const DEBT_LIMIT = 0.1\n", "const DEBT_LIMIT = 0.098\n")]),
    dict(name="debt_limit_high", tests=["devices"],
         edits=[(CONTROL, "const DEBT_LIMIT = 0.1\n", "const DEBT_LIMIT = 0.102\n")]),
    dict(name="debt_limit_in_simulated_time", tests=["devices"],
         edits=[(CONTROL, "if debt > DEBT_LIMIT", "if debt * pacer.pace > DEBT_LIMIT")]),
    dict(name="every_miss_is_an_overrun", tests=["devices"],
         edits=[(CONTROL, "debt > pacer.debt && (pacer.overruns += 1)", "pacer.overruns += 1")]),
    dict(name="debt_never_repaid", tests=["devices"],
         edits=[(CONTROL, "    pacer.debt = 0.0\n    # The slack", "    # The slack")]),
    # --- the keyword -----------------------------------------------------------
    dict(name="lead_default_zero", tests=["devices"],
         edits=[(SIM, "function run!(sim::Simulation; pace = Inf, margin = 0.003, lead = 0.01,",
                      "function run!(sim::Simulation; pace = Inf, margin = 0.003, lead = 0,")]),
    dict(name="lead_unused", tests=["devices"],
         edits=[(SIM, "pacer = Pacer(_lead_value(lead))", "pacer = (_lead_value(lead); Pacer(0.01))")]),
    dict(name="lead_admits_inf", tests=["devices"],
         edits=[(SIM, "lead ≥ 0 && isfinite(Float64(lead))", "lead ≥ 0")]),
    dict(name="lead_admits_negative", tests=["devices"],
         edits=[(SIM, "lead ≥ 0 && isfinite(Float64(lead))", "isfinite(Float64(lead))")]),
    dict(name="lead_checked_unconverted", tests=["devices"],
         edits=[(SIM, "isfinite(Float64(lead))", "isfinite(lead)")]),
    # --- the yields ------------------------------------------------------------
    dict(name="devices_yield_every_frame", tests=["devices"],
         edits=[(SIM, "const DEVICE_YIELD_INTERVAL_NS = 1_000_000\n", "const DEVICE_YIELD_INTERVAL_NS = 0\n")]),
    dict(name="devices_yield_every_10_ms", tests=["devices"],
         edits=[(SIM, "const DEVICE_YIELD_INTERVAL_NS = 1_000_000\n", "const DEVICE_YIELD_INTERVAL_NS = 10_000_000\n")]),
    dict(name="devices_first_top_holds", tests=["devices"],
         edits=[(SIM, START, "last_yield = time_ns()")]),
    dict(name="no_devices_yield_every_1_ms", tests=["devices"],
         edits=[(SIM, "yield_interval = rostered ? DEVICE_YIELD_INTERVAL_NS : YIELD_INTERVAL_NS",
                      "yield_interval = DEVICE_YIELD_INTERVAL_NS")]),
    dict(name="no_devices_first_top_yields", tests=["devices"],
         edits=[(SIM, START, "last_yield = zero(UInt64)")]),
]
