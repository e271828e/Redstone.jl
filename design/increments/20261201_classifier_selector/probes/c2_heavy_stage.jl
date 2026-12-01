# C2: the cost of one combination for the heaviest continuous stage 2 at hand: `LQRTracker`
# with hold and tracking, whose `engaged` is an `SVector{NU, Bool}`, so a refused build through
# it runs 2^NU evaluations. Sizes: the examples' tracker (NX = 5, NU = 2, NZ = 2) and a large
# one (NX = 12, NU = 6, NZ = 6). The loop closes through `z_ref`, `feedback` the identity.
#   cd ../classifier_selector && JULIA_LOAD_PATH="@" julia --startup-file=no --check-bounds=yes --project=test ../classifier_selector_probes/c2_heavy_stage.jl
include(joinpath(pwd(), "test/repl.jl"))
import Redstone.Library: LQRTracker, Fn, PID

function tracker_cycle(NX, NU, NZ)
    controller = LQRTracker(; K_fbk = fill(0.1, NU, NX), K_fwd = fill(0.2, NU, NZ),
                            K_int = fill(0.05, NU, NZ), Tt = 1.0, hold = true, tracking = true)
    loop_faces = (:z_ref,)
    outside = [face for face in keys(u_types(controller)) if !(face in loop_faces)]
    Group((; controller, feedback = Fn{SVector{NU, Float64}}(identity));
          local_wires = ("controller/u" => "feedback/u", "feedback/y" => "controller/z_ref"),
          input_wires = Tuple("$face" => "controller/$face" for face in outside))
end
refusal(model) = try build(model); nothing catch err; only(diagnostics(err)) end
for (NX, NU, NZ) in ((5, 2, 2), (12, 6, 6))
    model = tracker_cycle(NX, NU, NZ)
    d = refusal(model)
    seconds = minimum(@elapsed(refusal(model)) for _ in 1:5)
    println("LQRTracker NX=$NX NU=$NU NZ=$NZ: $(d.classification), traced $(d.traced); refused build ",
            round(1e3seconds; digits = 2), " ms over $(2^NU) combinations, ",
            round(1e6seconds / 2^NU; digits = 1), " µs per combination")
end
