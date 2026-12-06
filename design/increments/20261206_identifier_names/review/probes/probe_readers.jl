# Cold review probe: the face-selector readers after the parse.
# Run from the worktree: julia --startup-file=no --project=test <this file>
module PReaders
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))

struct Pose2{T}; ok::T; v::SVector{2,T}; end
Redstone.probe_value(::Type{Pose2{T}}) where {T} = Pose2(zero(T), zero(SVector{2,T}))

# a primitive root bare on both sides
struct BareBoth <: AbstractComponent end
x_init(::BareBoth) = nothing
u_types(::BareBoth) = SVector{2,Float64}
y_types(::BareBoth) = SVector{2,Float64}
y_feedthrough(::BareBoth, (; u)) = 2 .* u
# a primitive root named on both sides
struct NamedBoth <: AbstractComponent end
x_init(::NamedBoth) = nothing
u_types(::NamedBoth) = (w = Pose2{Float64},)
y_types(::NamedBoth) = (y = SVector{2,Float64},)
y_feedthrough(::NamedBoth, (; u)) = (y = u.w.v,)

function try_reads(build_, exec, sels; label = "")
    err = try
        got = gather_reads(_compile_reads(reads(; sels...), build_), exec)
        println("  ", label, " OK ", got)
        nothing
    catch err
        err
    end
    err === nothing && return
    if err isa DiagnosticError
        for d in diagnostics(err)
            println("  ", label, " ", nameof(typeof(d)), " reason=", getfield(d, :reason),
                    " field=", repr(getfield(d, :field)), " step=", repr(hasfield(typeof(d), :step) ? d.step : nothing),
                    " candidates=", hasfield(typeof(d), :candidates) ? d.candidates : nothing)
            println("     ", message(d))
        end
    else
        println("  ", label, " OTHER ", sprint(showerror, err)[1:min(end, 300)])
    end
end

println("== bare primitive root")
sim = Simulation(BareBoth(); Δt_frame = 1//10)
init!(sim, set(u = SVector(1.0, 2.0)))
b = sim.model.deployment.build; ex = sim.model.exec
for leaf in ("", "[2]", "u[2]", "[x]", ".1", "[1", "u..x", Symbol("[2]"), "1st", "u.x")
    try_reads(b, ex, (a = get_input_face(leaf),); label = "get_input_face($(repr(leaf)))")
end
for leaf in ("", "[2]", "y[2]", "[x]", "]", "y[", "u", "u[1]")
    try_reads(b, ex, (a = get_output_face(leaf),); label = "get_output_face($(repr(leaf)))")
end
println("== named primitive root")
sim2 = Simulation(NamedBoth(); Δt_frame = 1//10)
init!(sim2, set(u = (w = Pose2(1.0, SVector(2.0, 3.0)),)))
b2 = sim2.model.deployment.build; ex2 = sim2.model.exec
for leaf in ("", "[2]", ".ok", "[x]", ".1", "w.ok", Symbol("w.v[2]"), "w.v[3]", "w.nope", "W.ok", "w[1]", "y", "y[1]")
    try_reads(b2, ex2, (a = get_input_face(leaf),); label = "get_input_face($(repr(leaf)))")
end
for leaf in ("", "[1]", ".x", "y[1]", "w", "w.ok", "z.ok")
    try_reads(b2, ex2, (a = get_output_face(leaf),); label = "get_output_face($(repr(leaf)))")
end
println("== assembly root, mounted")
inner = Group((; c = NamedBoth()); input_wires = ("w" => "c/w",), output_wires = ("c/y" => "yy",))
outer = Group((; inner); input_wires = ("w2" => "inner/w",), output_wires = ("inner/yy" => "y2",))
sim3 = Simulation(outer; Δt_frame = 1//10)
init!(sim3, set(u = (w2 = Pose2(1.0, SVector(2.0, 3.0)),)))
b3 = sim3.model.deployment.build; ex3 = sim3.model.exec
for (sel, lab) in ((get_input_face("w.v[1]"), "at inner: get_input_face(\"w.v[1]\")"),
                   (get_input_face("w2.v[1]"), "at inner: get_input_face(\"w2.v[1]\")"),
                   (get_input_face(""), "at inner: get_input_face(\"\")"),
                   (get_input_face("[1]"), "at inner: get_input_face(\"[1]\")"),
                   (get_input_face(".x y"), "at inner: get_input_face(\".x y\")"),
                   (get_output_face("yy[2]"), "at inner: get_output_face(\"yy[2]\")"),
                   (get_output_face("w.ok"), "at inner: get_output_face(\"w.ok\")"))
    err = try
        println("  ", lab, " OK ", gather_reads(_compile_reads(at("inner", reads(a = sel)), b3), ex3)); nothing
    catch err; err end
    err === nothing && continue
    for d in diagnostics(err)
        println("  ", lab, " ", nameof(typeof(d)), " reason=", d.reason, " field=", repr(d.field), " path=", repr(d.path), " mount=", repr(d.mount))
        println("     ", message(d))
    end
end
println("== binding (attach!)")
for sel in (get_input_face("w.nope"), get_output_face("y.x"), get_input_face("1.x"))
    sim4 = Simulation(NamedBoth(); Δt_frame = 1//10)
    err = try attach!(sim4, Pad("t"), Readout(a = sel)); nothing catch err; err end
    if err === nothing
        println("  attach ", sel, " OK")
    else
        for d in diagnostics(err)
            println("  attach ", sel, " ", nameof(typeof(d)), " reason=", d.reason, " field=", repr(d.field))
        end
    end
end
println("== tap (linearize)")
for (u_sel, y_sel) in ((get_input_face("w.v[1]"), get_output_face("y[2]")),
                       (get_input_face("w.v.x"), get_output_face("y[2]")),
                       (get_input_face("w x"), get_output_face("y[2]")),
                       (get_input_face("[1]"), get_output_face("y")),
                       (get_input_face("w.ok"), get_output_face("yy")))
    sim5 = Simulation(NamedBoth(); Δt_frame = 1//10)
    init!(sim5, set(u = (w = Pose2(1.0, SVector(2.0, 3.0)),)))
    err = try
        lin = linearize(sim5.model, taps(u = (a = u_sel,), y = (b = y_sel,)))
        println("  tap ", u_sel, " / ", y_sel, " OK D=", lin.D); nothing
    catch err; err end
    err === nothing && continue
    if err isa DiagnosticError
        for d in diagnostics(err)
            println("  tap ", u_sel, " / ", y_sel, " ", nameof(typeof(d)), " reason=", getfield(d, :reason),
                    " field=", hasfield(typeof(d), :field) ? repr(d.field) : "-")
            println("     ", message(d))
        end
    else
        println("  tap OTHER ", sprint(showerror, err)[1:min(end, 400)])
    end
end
end
