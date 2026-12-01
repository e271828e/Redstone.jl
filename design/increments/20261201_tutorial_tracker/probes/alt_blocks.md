# Rejected alternatives for chapter 9's page, as blocks

Each is a hunk of `docs/src/tutorial/tracker.md` that the reading rejected. Outputs are the probes'.

## A. The refusal shown is the tracker's label check

In place of the foreign `TRACKER` at "Where this chapter ends", after the tracker's block. The
last section then passes `RedstoneExamples.TRACKER` with a sentence and no refusal. Output from
`p03_refusals.jl`.

    PROSE: the tracker's wires follow the labels' order, and a linearization of a tap set in another order is refused.

    ```@repl tracker
    permuted = linearize(aircraft, taps(x = (h = get_state("", :h), q = get_state("", :q), θ = get_state("", :θ),
                                             γ = get_state("", :γ), V = get_state("", :V)),
                                        u = (δe = get_input_face(:δe), δt = get_input_face(:δt)),
                                        y = (h = get_output("", :h), V = get_output("", :V))));
    tracker(permuted)
    ```

    ERROR: ArgumentError: the tracker packs the labels (V, γ, θ, q, h), (δe, δt) and (h, V); the linearization has (:h, :q, :θ, :γ, :V), (:δe, :δt) and (:h, :V)

## B. A zoom on one handover

After the tour's figure, the handover to the tracker in steady flight, 149 s to 152 s, the standby
tracker's commands in black and solid by R31. `figB_150.png`; `figB_65.png` is the same at the
handover mid-climb and `figB_120.png` the hand-back to the cascade, with the tracker in black.
The flight's `series` then also reads `δe_tracker = get_output("tracker/u_unpack", :out1)` and
`δt_tracker = get_output("tracker/u_unpack", :out2)`.

    ```@example tracker
    around = window(149, 152)
    fig = Figure()
    ax_δe = Axis(fig[1, 1]; ylabel = "δe (rad)")
    ax_δt = Axis(fig[2, 1]; ylabel = "δt", xlabel = "t (s)")
    lines!(ax_δe, flight.t[around], flight.δe_tracker[around]; color = :black)
    lines!(ax_δe, flight.t[around], flight.δe[around]; color = :crimson)
    lines!(ax_δt, flight.t[around], flight.δt_tracker[around]; color = :black)
    lines!(ax_δt, flight.t[around], flight.δt[around]; color = :slategray)
    linkxaxes!(ax_δe, ax_δt)
    hidexdecorations!(ax_δe; grid = false)
    fig
    ```

## C. `lqr_gains` imported, no ControlSystemsBase in the docs

The gains block becomes one line, `import RedstoneExamples: lqr_gains` joins the first block, and
`docs/Project.toml` and the index's install lines lose ControlSystemsBase. `SVector` still needs
StaticArrays for `tracker`, unless it comes as `import RedstoneExamples: SVector`, a name the
package does not own.
