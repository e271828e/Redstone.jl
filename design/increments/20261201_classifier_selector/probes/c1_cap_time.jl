# C1: the cap at 65,536. Time a refused build of `AllFlagsPick{16}` (65,536 evaluations) and
# `{17}` (structural), under the gate's `--check-bounds=yes`.
#   cd ../classifier_selector && JULIA_LOAD_PATH="@" julia --startup-file=no --check-bounds=yes --project=test ../classifier_selector_probes/c1_cap_time.jl
include(joinpath(pwd(), "test/repl.jl"))
flags_loop(picker) = Group((p = picker, g = Gain(1.0));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a"), input_wires = ("b" => "p/b", "flags" => "p/flags"))
refusal(model) = try build(model); nothing catch err; only(diagnostics(err)) end
for N in (1, 10, 16, 17)
    first_seconds = @elapsed (d = refusal(flags_loop(AllFlagsPick{N}())))
    again = @elapsed refusal(flags_loop(AllFlagsPick{N}()))
    println("AllFlagsPick{$N}: $(d.classification), traced $(d.traced); first ",
            round(first_seconds; digits = 2), " s, again ", round(again; digits = 3), " s, per combination ",
            N <= 16 ? round(1e6 * again / 2^N; digits = 1) : "-", " µs")
end
