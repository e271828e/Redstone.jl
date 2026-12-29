# --- the precompile workload (§9.7) ----------------------------------------------
# A fresh process declares component types, a device type and an operator of its
# own, as a user's file and the packages it loads do, then runs the call that
# built the package image. A Redstone method it still compiles is one the image
# lacks or one the declarations invalidated. `test_build.jl`'s
# specialization counts hold the other half, that a new type needs no new code.

const DECLARATIONS = """
using Redstone, StaticArrays
import Redstone: AbstractComponent, AbstractDevice, StateEvent, StopFlag, NO_STOP, x_init,
    s_init, m_init, ws_init, u_types, y_types, y_state, y_feedthrough, x_deriv, s_update,
    x_projection, state_events, stop_reason, local_wires, input_wires, output_wires,
    sample_times, init!, loop, shutdown!, unblock!

struct Oscillator <: AbstractComponent end
x_init(::Oscillator) = SVector(0.0, 0.0)
u_types(::Oscillator) = Float64
y_types(::Oscillator) = Float64
y_state(::Oscillator, (; x)) = x[1]
x_deriv(::Oscillator, (; x, u)) = SVector(x[2], u - x[1] - 0.6x[2])

struct Regulator <: AbstractComponent end
s_init(::Regulator) = 0.0
u_types(::Regulator) = (r = Float64, y = Float64)
y_types(::Regulator) = (u = Float64,)
y_feedthrough(::Regulator, (; s, u)) = (u = 2.0 * (u.r - u.y) + s,)
s_update(::Regulator, (; s, u)) = s + 0.02 * (u.r - u.y)

struct Crossings <: AbstractComponent end
x_init(::Crossings) = nothing
m_init(::Crossings) = (count = 0,)
u_types(::Crossings) = Float64
y_types(::Crossings) = (count = Int,)
y_state(::Crossings, (; m)) = (count = m.count,)
state_events(::Crossings) =
    (cross = StateEvent((_, (; u)) -> u - 0.02, (_, (; m)) -> (m = (count = m.count + 1,),); localized = true),)

struct Attitude <: AbstractComponent end
x_init(::Attitude) = SVector(1.0, 0.0)
ws_init(::Attitude, ::Type{T}) where {T} = zeros(T, 2)
y_types(::Attitude) = (stop = StopFlag,)
y_state(::Attitude, _) = (stop = NO_STOP,)
x_deriv(::Attitude, (; x)) = SVector(-x[2], x[1])
x_projection(::Attitude, x) = x / sqrt(x[1]^2 + x[2]^2)
stop_reason(::Attitude) = "never"

struct Loop <: AbstractComponent
    plant::Oscillator
    ctl::Regulator
end
local_wires(::Loop) = ("ctl/u" => "plant/u", "plant/y" => "ctl/y")
input_wires(::Loop) = ("r" => "ctl/r",)
output_wires(::Loop) = ("plant/y" => "y",)
sample_times(::Loop) = (;)

struct Panel <: AbstractDevice end
init!(::Panel) = nothing
loop(::Panel, handle) = nothing
shutdown!(::Panel) = nothing
unblock!(::Panel) = nothing
"""

# What a loaded package adds to Base, each method of a kind that has thrown away
# part of the image. Compiled code that calls such a function on a value or a
# type inference does not know depends on all its methods.
const PACKAGE_METHODS = """
struct Polynomial{T} end
Base.:*(p::P, ::T) where {T, P <: Polynomial{T}} = p
struct PathLike end
Base.convert(::Type{String}, ::PathLike) = ""
Base.iterate(::Base.KeySet{PathLike, <:Dict{PathLike}}, ::Int) = nothing
Base.iterate(::Base.KeySet{<:Any, <:Dict{<:Any, PathLike}}, ::Int) = nothing
struct TextLike <: AbstractString end
Base.print(::IO, ::TextLike) = nothing
Base.convert(::Type{String}, ::TextLike) = ""
struct CountLike <: Integer end
Base.:|(::CountLike, ::Union{Missing, Integer}) = true
Base.:!=(::CountLike, ::CountLike) = false
Base.:(==)(::Nothing, ::CountLike) = false
Base.fill(::CountLike, ::Int) = CountLike[]
Base.unsafe_load(::Ptr{CountLike}) = CountLike()
struct ParticleLike <: Real end
Base.:>(::ParticleLike, ::Int) = true
Base.add_sum(::Real, p::ParticleLike) = p
struct VectorLike{N} <: AbstractVector{Float64} end
Base.length(::Type{<:VectorLike{N}}) where {N} = N
Base.size(::Type{<:VectorLike{N}}) where {N} = (N,)
Base.convert(::Type{NamedTuple}, ::VectorLike) = (;)
struct StyleLike <: Broadcast.BroadcastStyle end
Base.Broadcast.materialize!(::StyleLike, dest, ::Broadcast.Broadcasted) = dest
struct TangentLike end
Base.:+(::Any, ::TangentLike) = nothing
Base.:-(::Any, ::TangentLike) = nothing
Base.:*(::Any, ::TangentLike) = nothing
struct CallableLike <: Function end
Base.:(==)(::Tuple{CallableLike}, ::Tuple{CallableLike}) = true
Base.print(::IO, ::CallableLike) = nothing
struct ResultLike end
Base.:(==)(::ResultLike, ::Symbol) = false
Base.in(::ResultLike, ::AbstractArray) = false
Base.string(::ResultLike, separator) = ""
Base.enumerate(::ResultLike) = ()
Base.convert(::Type{T}, ::ResultLike) where {T <: Tuple} = ()
"""

const DECLARE_THEN_WORKLOAD = DECLARATIONS * PACKAGE_METHODS * "Redstone.workload()"

# A first session on a model of the declared components, from its build to its displays.
const DECLARE_THEN_SESSION = DECLARATIONS * PACKAGE_METHODS * """
# These five stand in the session alone, since they also reach `vcat`. The workload
# calls it on untyped values, in `realize` and to show a linearization and a trim
# report, and this session does not.
Base.promote_rule(::Type{String}, ::Type{<:PathLike}) = Any
(::Type{T})(::CountLike) where {T <: Integer} = zero(T)
Base.convert(::Type{T}, ::CountLike) where {T <: Integer} = zero(T)
Base.:(:)(::Integer, ::CountLike) = 1:0
Base.:>=(::ParticleLike, ::Int) = true
import Redstone: Absolute, Group, Simulation, at, checkpoint, combine, get_output, init!, latest,
    modes, override, overlay!, reads, replay!, restore!, run!, series, set, signal, stage!, state, step!, trace

displayed(artifact) = sprint(show, MIME"text/plain"(), artifact)
model = Group((regulator = Regulator(), body = Group((oscillator = Oscillator(), crossings = Crossings());
            input_wires = ("force" => "oscillator/u",), local_wires = ("oscillator/y" => "crossings/u",),
            output_wires = ("oscillator/y" => "position",)));
    input_wires = ("reference" => "regulator/r",),
    local_wires = ("regulator/u" => "body/force", "body/position" => "regulator/y"),
    sample_times = (regulator = Absolute(1//50),))
sim = Simulation(model; h_max = 1//100)
displayed(sim.model.deployment.build)
condition = combine(set(u = (reference = 0.0,)), at("body/oscillator", set(x = SVector(0.0, 0.1))))
init!(sim, override(condition, set(u = (reference = 1.0,))))
step!(sim; t_plus = 1)
stage!(sim, "reference" => 0.5)
run!(sim; t_end = 3.0)
displayed(sim)
signal(sim, "body/crossings", :count), state(sim, "body/oscillator"), modes(sim, "body/crossings"), latest(sim)
displayed(series(sim, reads(position = get_output("body/oscillator"), count = get_output("body/crossings", :count))))
replay!(sim, trace(sim))
run!(sim)
overlay!(sim, at("regulator", set(s = 0.1)))
restore!(sim, checkpoint(sim))
"""

# The functions of Redstone a new model may still compile, one line per cause.
const COMPILED_PER_MODEL = Set([
    "x_deriv", "y_state", "y_feedthrough", "s_update",             # its own stages
    "_check_handler",                                              # the probe of its handlers
    "_run_chunk",                                                  # the chunks of its entries
    "flatten!",                                                    # the shape of a state
    "Group", "set", "combine", "override", "reads", "Series",      # the labels and shapes it writes
    "Simulation",                                                  # the entry of a keyword call
])

# A first harness stage on the workload's model. The trace names only a
# compile's root, never a static callee such as the shim `stage_writes!`.
const STAGE_ON_WORKLOAD_MODEL = """
using Redstone
import Redstone: Simulation, build, stage!
sim = Simulation(build(Redstone.workload_loop()); h_max = 1//1000)
stage!(sim, "disturbance" => 0.1)
"""

# A device's first stage on the workload's model, printing how many compiled
# specializations of the shim it adds. Its process is its own, since a trace
# names the `stage!` that compiles for the new handle type. A specialization
# counts once a native CodeInstance valid in this world has code, which neither
# inference alone nor an invalidated image leaves.
const DEVICE_STAGE_ON_WORKLOAD_MODEL = """
using Redstone
import Redstone: AbstractBinding, AbstractDevice, Simulation, attach!, build, claims, is_input, loop, stage!
struct Stager <: AbstractDevice end
loop(::Stager, handle) = nothing
struct Claiming <: AbstractBinding end
is_input(::Claiming) = true
claims(::Claiming) = ("disturbance",)
handle = attach!(Simulation(build(Redstone.workload_loop()); h_max = 1//1000), Stager(), Claiming())
function compiled(mi)
    (mi === nothing || !isdefined(mi, :cache)) && return false
    ci = mi.cache
    while true
        ci.owner === nothing && ci.max_world == typemax(UInt) && ci.invoke != C_NULL && return true
        isdefined(ci, :next) || return false
        ci = ci.next
    end
end
shims() = count(compiled, Base.specializations(only(methods(Redstone.stage_writes!))))
before = shims()
stage!(handle, "disturbance" => 0.1)
print(shims() - before)
"""

# Whether the image holds the loop as inferred for a `Simulation` of unknown
# parameters. Without it a first `Threads.@spawn run!(sim)` on a global `sim` spends
# 60 ms on that inference, whose code never runs.
const LOOP_OF_AN_UNTYPED_SIMULATION = """
using Redstone
untyped(mi) = mi !== nothing && mi.specTypes.parameters[2] === Redstone.Simulation &&
              isdefined(mi, :cache) && mi.cache.max_world == typemax(UInt)
print(any(untyped, Base.specializations(only(methods(Redstone._advance!)))))
"""

# A fresh process's command. An instrumented one ignores the image's native code.
fresh_julia() = `$(filter(flag -> !startswith(flag, "--code-coverage"), Base.julia_cmd().exec)) --project=$(Base.active_project())`

# The methods a fresh process running `script` compiles, its exit hooks included.
function traced_in_fresh_process(script)
    mktempdir() do dir
        trace_file = joinpath(dir, "trace.jl")
        run(`$(fresh_julia()) --trace-compile=$trace_file -e $script`)
        readlines(trace_file)
    end
end
compiled_in_fresh_process(script) = filter(contains("Redstone"), traced_in_fresh_process(script))

# The name of the Redstone function a traced `precompile(Tuple{…})` compiles, a
# keyword call's or a closure's owner included, or `nothing` for another package's.
# Julia 1.14 prints a constructor's type as `Core.TypeEgal{…}`, 1.13 as `Type{…}`.
function redstone_callee(statement)
    arguments = Meta.parse(statement).args[2].args
    head = string(arguments[2])
    head == "typeof(Core.kwcall)" && (head = string(arguments[4]))
    named = match(r"^(?:typeof\(|(?:Type|Core\.TypeEgal)\{\(*)?Redstone\.(?:var\"#+)?([\w!]+)", head)
    named === nothing ? nothing : String(named[1])
end

function test_precompile()
    @testset "declaring components beside a package's methods costs a cold process none of the package image (§9.7, D-289)" begin
        compiled = compiled_in_fresh_process(DECLARE_THEN_WORKLOAD)
        foreach(statement -> println(first(statement, 200)), first(compiled, 20))
        @test length(compiled) == 0
    end

    # The packages a user loads beside Redstone add methods to Base functions.
    @testset "loading a package after Redstone costs a process no function of the package image but the workload itself (§9.7, D-289)" begin
        callees = filter(!isnothing, redstone_callee.(
            compiled_in_fresh_process("using Redstone, ComponentArrays; Redstone.workload()")))
        @test isempty(setdiff(callees, ["workload"]))
    end

    @testset "a session on a new model, beside a package's methods, compiles its stages, its chunks and its shapes alone (§9.7, D-289)" begin
        callees = filter(!isnothing, redstone_callee.(compiled_in_fresh_process(DECLARE_THEN_SESSION)))
        @test "_run_chunk" in callees
        @test isempty(setdiff(callees, COMPILED_PER_MODEL))
    end

    @testset "the image holds the workload's harness stage, so a first one on its model compiles none (§9.7, §11.4, D-289)" begin
        staging = filter(contains("stage"), compiled_in_fresh_process(STAGE_ON_WORKLOAD_MODEL))
        foreach(statement -> println(first(statement, 200)), staging)
        @test isempty(staging)
    end

    @testset "the image holds the shim of a device's one-pair stage, so a first one compiles no specialization of it (§9.7, §11.4, D-289)" begin
        @test read(`$(fresh_julia()) -e $DEVICE_STAGE_ON_WORKLOAD_MODEL`, String) == "0"
    end

    @testset "the image holds the loop's inference for a simulation of unknown type, which a task over a script's global asks for (§9.7, D-289)" begin
        @test read(`$(fresh_julia()) -e $LOOP_OF_AN_UNTYPED_SIMULATION`, String) == "true"
    end

    # A SIGTERM that lands in a compile runs the exit hooks on the compiling
    # thread, so a hook that has to compile waits for that compile forever.
    @testset "loading the package leaves none of Julia's exit hooks to compile, so a process stopped as it compiles exits (§9.7)" begin
        # What follows `loaded` in the trace is compiled at exit.
        trace = traced_in_fresh_process("using Redstone; loaded() = getpid(); loaded()")
        compiled = trace[findlast(contains("loaded"), trace)+1:end]
        foreach(statement -> println(first(statement, 200)), compiled)
        @test isempty(compiled)
    end
end
