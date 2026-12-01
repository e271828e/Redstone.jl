# The reviewer's candidate tests for the survivors, run by `mutants.jl` as `:extra`.
import Redstone: AbstractComponent, x_init, u_types, y_types, y_direct, build, Group, diagnostics,
                 InternalInvariant
const Gain = RedstoneTests.Gain

# Under `flag` the arm branches on the tagged `a`: the global tracer refuses and the fallback
# routes `a`; the other arm routes `b`. The probe point's `flag` is false.
struct SampledFlag <: AbstractComponent end
x_init(::SampledFlag) = nothing
u_types(::SampledFlag) = (a = Float64, b = Float64, flag = Bool)
y_types(::SampledFlag) = (y = Float64,)
y_direct(::SampledFlag, (; u)) = (y = u.flag ? (u.a > 0 ? 2u.a : -u.a) : u.b,)

# The same with the arms swapped, so the sampled combination comes first and a global one last.
struct SampledFirst <: AbstractComponent end
x_init(::SampledFirst) = nothing
u_types(::SampledFirst) = (a = Float64, b = Float64, flag = Bool)
y_types(::SampledFirst) = (y = Float64,)
y_direct(::SampledFirst, (; u)) = (y = !u.flag ? (u.a > 0 ? 2u.a : -u.a) : u.b,)

struct InvariantArm <: AbstractComponent end
x_init(::InvariantArm) = nothing
u_types(::InvariantArm) = (a = Float64, b = Float64, flag = Bool)
y_types(::InvariantArm) = (y = Float64,)
y_direct(::InvariantArm, (; u)) = (y = u.flag ? throw(InternalInvariant("arm")) : u.a + u.b,)

struct TuplePacker <: AbstractComponent end
x_init(::TuplePacker) = nothing
u_types(::TuplePacker) = (u = Float64,)
y_types(::TuplePacker) = (y = @NamedTuple{on::Bool, gain::Float64},)
y_direct(::TuplePacker, (; u)) = (y = (on = false, gain = u.u),)
struct TuplePick <: AbstractComponent end
x_init(::TuplePick) = nothing
u_types(::TuplePick) = (b = Float64, cmd = @NamedTuple{on::Bool, gain::Float64})
y_types(::TuplePick) = (y = Float64,)
y_direct(::TuplePick, (; u)) = (y = u.cmd.on ? u.cmd.gain : u.b,)

@enum Gear LOW HIGH
import Redstone: m_init
struct MixedPick <: AbstractComponent end
x_init(::MixedPick) = nothing
m_init(::MixedPick) = (on = false, gear = LOW)
u_types(::MixedPick) = (a = Float64, b = Float64, gear = Gear, flag = Bool)
y_types(::MixedPick) = (y = Float64,)
y_direct(::MixedPick, (; m, u)) = (y = u.gear == HIGH && !u.flag && m.on && m.gear == LOW ? u.a : u.b,)

struct FlagOf <: AbstractComponent end
x_init(::FlagOf) = nothing
u_types(::FlagOf) = (e = Float64,)
y_types(::FlagOf) = (y = Bool,)
y_direct(::FlagOf, (; u)) = (y = false,)

function extra_tests()
    failure = RedstoneTests.failure
    @testset "extra: a sampled member is traced under every value of its Bool" begin
        for picker in (SampledFlag(), SampledFirst())
            d = only(diagnostics(failure(() -> build(
                Group((p = picker, g = Gain(1.0));
                      local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                      input_wires = ("b" => "p/b", "flag" => "p/flag"))))))
            @test d.classification === :real && isempty(d.dead)
            @test d.traced == ["p" => :sampled, "g" => :global]
        end
    end
    @testset "extra: an InternalInvariant inside a member's trace leaves the build" begin
        @test_throws InternalInvariant build(
            Group((p = InvariantArm(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                  input_wires = ("b" => "p/b", "flag" => "p/flag")))
    end
    @testset "extra: a throw while a face's value is made traces the member structurally" begin
        d = only(diagnostics(failure(() -> build(
            Group((p = TuplePick(), q = TuplePacker());
                  local_wires = ("p/y" => "q/u", "q/y" => "p/cmd"), input_wires = "b" => "p/b")))))
        @test d.classification === :real
        @test d.traced == ["p" => :structural, "q" => :global]
    end
    @testset "extra: a member routing two loop faces under the two values keeps both hops" begin
        FlagPick = RedstoneTests.FlagPick
        d = only(diagnostics(failure(() -> build(
            Group((p = FlagPick(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a", "g/out" => "p/b"),
                  input_wires = ("flag" => "p/flag",))))))
        @test d.classification === :real && isempty(d.dead)
    end
    @testset "extra: an enum input and a Bool mode pair in the walk's order" begin
        d = only(diagnostics(failure(() -> build(
            Group((p = MixedPick(), g = Gain(1.0));
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a"),
                  input_wires = ("b" => "p/b", "gear" => "p/gear", "flag" => "p/flag"))))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :global, "g" => :global]
    end
    @testset "extra: a Bool face from inside the cluster holds its hop" begin
        FlagPick = RedstoneTests.FlagPick
        d = only(diagnostics(failure(() -> build(
            Group((p = FlagPick(), g = Gain(1.0), f = FlagOf());
                  local_wires = ("p/y" => "g/e", "g/out" => "p/a", "p/y" => "f/e", "f/y" => "p/flag"),
                  input_wires = ("b" => "p/b",))))))
        @test d.classification === :real && isempty(d.dead)
        @test d.traced == ["p" => :global, "g" => :global, "f" => :structural]
    end
end
