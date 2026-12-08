# Trial probe (roadmap_test_suite.md, item 3): where the bytes of frames 3 to 16
# come from in test_stepper.jl's "the attempt loop allocates nothing" testset.
# Run from the worktree, with the default load path so that Profile loads:
#
#   julia -t auto --startup-file=no --check-bounds=yes --project=test ../allocation_trial_probes/stepper_frames.jl
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using Profile
Core.eval(RedstoneTests, quote
    function probed_model()
        model = Model(seam_rig(); Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20,
                      algorithm = Scheduled(1/16; every = 2, factor = 0.5, record = false))
        init!(model, set(u = (ref = 0.7,)))
        frames!(model, 2)
        model
    end
    probed_frame!(model, k) = frame!(model, k)
end)
model = RedstoneTests.probed_model()
RedstoneTests.probed_frame!(model, 3)                     # frame 3 unprofiled, so the profiler's own first use is out
Profile.Allocs.clear()
Profile.Allocs.@profile sample_rate = 1 RedstoneTests.probed_frame!(model, 4)
results = Profile.Allocs.fetch()
println("allocations in frame 4: ", length(results.allocs), ", bytes ", sum(a.size for a in results.allocs; init = 0))
for a in results.allocs
    println(a.type, "  ", a.size, " B")
    shown = 0
    for frame in a.stacktrace
        s = string(frame)
        (occursin("Redstone", s) || occursin("test_", s) || occursin("fixtures", s)) || continue
        println("     ", s[1:min(end, 170)])
        (shown += 1) ≥ 8 && break
    end
end
