#!/usr/bin/env julia
#
# Predecessor-name guard for spec.md (`rules/spec_rules.md`, "The spec stands
# without Flight.jl"). It errors on:
#
#   - a name of Flight.jl, its packages, files, types or functions anywhere
#     before the citation link definitions, code fences included, except in
#     the Origins paragraphs of §1;
#   - a subscripted kinematic symbol outside §8.6.
#
# `NAMES` lists the names the spec once used. The check cannot see a sentence
# that argues from the predecessor without naming it; cold readers judge that.
# The sweep's record is design/increments/20261130_flight_strip/.
#
# A draft. It runs from this folder until the owner rules where it lives.
#
# Usage:  julia design/increments/20261130_flight_strip/check_predecessor.jl

const SPEC = normpath(joinpath(@__DIR__, "..", "..", "spec.md"))

const NAMES = Regex(join([
    raw"Flight\.jl", "FlightCore", "FlightPhysics", "FlightApps",
    raw"f_ode!", raw"f_step!", raw"f_init!", raw"f_periodic!", raw"user_callback!",
    "Subsampled", "SavingCallback", "SimControl", "io_lock", raw"assign!",
    raw"assign_input!", "SimulationTermination", "InputMappingError",
    "compact_backtrace", "LostBalance", "robot2d", "LinearizedSS",
    "[XUY]StateSpace", "AbstractTrimState", "TrimState", "SystemsInitializer",
    "θ_constraint", "StrutGeometry", raw"c172\w*", raw"C172\w*", raw"Cessna\w*",
    raw"T16000M\w*", raw"XPlane\w*", "AirData", raw"\bFRC\b",
    raw"(?:piston|network|sim|control)\.jl"], "|"))

const SYMBOLS = r"\b(?:q_eb|q_nb|ω_eb_b|v_eb_b|r_eb_e|θ_nb|f_c_c|ω_ic_c|a_ib_b|α_ib_b|t_bc)\b"

function main()
    lines = readlines(SPEC)
    stop = findfirst(startswith("<!-- citation link definitions"), lines)
    stop === nothing && error("citation link definitions marker not found")
    errors = String[]
    origins, strapdown = false, false
    for k in 1:stop-1
        l = lines[k]
        if startswith(l, "#")
            origins = l == "#### Origins"
            occursin(r"^#{2,3} ", l) && (strapdown = startswith(l, "### 8.6 "))
        end
        if !origins
            for m in eachmatch(NAMES, l)
                push!(errors, "spec.md:$k: predecessor name `$(m.match)` outside Origins")
            end
        end
        if !strapdown
            for m in eachmatch(SYMBOLS, l)
                push!(errors, "spec.md:$k: kinematic symbol `$(m.match)` outside §8.6")
            end
        end
    end
    if isempty(errors)
        println("OK — no predecessor name outside Origins, no kinematic symbol outside §8.6.")
    else
        foreach(println, errors)
        println("\n$(length(errors)) violation(s).")
        exit(1)
    end
end

main()
