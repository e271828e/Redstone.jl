# Signals are bits types: the patterns that replace a reference

*A companion explainer, not normative text. It was written on 2026-12-14,
when the user ruled that a signal is a bits type, and ahead of the spec's
amendment, which the first item of `pending.md`'s work order lands. Until
then [§4.1][s4-1], [§4.3][s4-3], [§4.4][s4-4] and [§7.3][s7-3] still admit what this document says is
refused. The discussion and the inventory are in
`../reports/20261214_bits_only_signals/report.md`. Once the spec is
amended it is the ground truth, and if this document and the spec ever
disagree, the spec wins. Every name in the sketches is illustrative.*

Everything here answers one question. **A port can no longer carry a
reference, a `Symbol` or a function. What does an author write instead?**

## 1. The rule and the short answers

Every leaf of a port value is a bits type: a number, a `Bool`, an enum, or
a struct or static array of these. A type for which `isbitstype` is false
is refused at build, and so is a type that subtypes `Function`.

| What the port carried | What to write | Section |
|---|---|---|
| A reference to constant bulk data | Hold the data on each consumer | 2 |
| A parametric field, such as a standard atmosphere | Nothing changes, it is a bits type | 3 |
| Bulk data with a part that varies | Send the varying part, hold the data | 4 |
| A `Symbol` label | An enum | 5 |
| A function or a closure | A callable struct | 6 |
| An optional value | A flag beside the value | 7 |
| A short list of varying length | A static array and a count | 7 |
| Bulk data that itself evolves | One component, or a patch by wire | 8 |

## 2. Constant bulk data: hold it on the consumer

Three landing-gear legs query one terrain grid. The grid is loaded once and
never written. It is configuration, so it belongs on the component
instance, where [§7.3][s7-3] already places lookup tables.

```julia
struct GridTerrain <: AbstractTerrainField
    z::Matrix{Float64}
    origin::SVector{2,Float64}
    spacing::Float64
end

struct Leg{F<:AbstractTerrainField} <: AbstractComponent
    terrain::F                                   # instance data, frozen
end
y_feedthrough(leg::Leg, (; x)) =
    (; contact = ray_intersect(leg.terrain, wheel_point(leg, x), down))

Ldg(terrain) = Group((; left = Leg(terrain), right = Leg(terrain), nose = Leg(terrain)); …)
Aircraft(; terrain) = Group((; ldg = Ldg(terrain), …); …)
```

The model's constructor hands the one object down, level by level. All
three legs hold the same grid, by reference. Nothing is copied.

**Swapping the terrain** is one argument at the top. The type parameter `F`
makes each build compile for its own terrain.

```julia
Aircraft(terrain = FlatTerrain(0.0))
Aircraft(terrain = load_dem("alps.tif"))
```

**With several kinds of bulk data**, pass one environment value so that
constructors take one argument.

```julia
environment = (terrain = load_dem("alps.tif"), wind_grid = load_grib("forecast.grb"))
Aircraft(environment)
```

Three things are the author's to keep. The wire used to guarantee the first
and to show the third.

- **One source.** Nothing checks that every consumer received the same
  object. Build the object once and pass it down.
- **Frozen data.** Nobody writes shared instance data during a run. A
  memoizing interpolator or a lazy loader inside it is a write.
- **Visibility.** The wiring no longer shows that a leg depends on the
  terrain. The constructor's signature does.

**A device that needs the data**, such as a display that draws the terrain,
receives the same object from the script that builds the model.

## 3. A parametric field is already a bits type

A standard atmosphere with a wind is five numbers. It travels as a signal
exactly as before.

```julia
struct ISAField{T} <: AbstractAtmosphere
    T_sl::T
    p_sl::T
    wind::SVector{3,T}
end
airdata(field::ISAField, pos, vel) = …          # the query, a method

y_types(::Atmosphere) = (air = ISAField{Float64},)
y_feedthrough(atm::Atmosphere, (; u)) = (air = atmospheric_field(atm; u.T_sl, u.p_sl, u.wind),)

u_types(::Wing) = (air = AbstractAtmosphere, …)
function y_feedthrough(w::Wing, (; u, x))
    left = airdata(u.air, tip(w, x, :left), velocity(x))
    right = airdata(u.air, tip(w, x, :right), velocity(x))
    …
end
```

- The signal carries the numbers. The query is the method `airdata`, which
  is code.
- The consumer declares an abstract entry and queries at any points it
  likes, so it depends on the query and not on the struct's fields.
- The walk opens the struct into real leaves. Under a `Dual` activation
  `T` follows the scalar, so a linearization sees the wind's effect.
- The log holds five columns of numbers.
- The value-level constructor of [§8.2][s8-2] is unchanged.

## 4. Bulk data with a part that varies: split it

A forecast wind grid with a moving storm has two halves. The grid is frozen.
The storm's position and an intensity vary. Send the varying half as a
signal, hold the frozen half on the consumer, and join them there.

```julia
struct WeatherState{T}                           # a bits type
    storm::SVector{2,T}
    intensity::T
end
struct WindField{G,T}                            # joined on the consumer's stack
    grid::G
    state::WeatherState{T}
end
wind(field::WindField, pos, t) = …               # interpolate the grid, add the storm

y_types(::Weather) = (state = WeatherState{Float64},)
y_state(::Weather, (; x, u)) = (state = WeatherState(x.storm, u.intensity),)

struct Wing{G} <: AbstractComponent
    wind_grid::G                                 # frozen instance data
end
u_types(::Wing) = (weather = WeatherState{Float64},)
y_feedthrough(w::Wing, (; u, x, t)) =
    (; gust = wind(WindField(w.wind_grid, u.weather), position(x), t))
```

Building `WindField` in the stage allocates nothing, since it wraps an
existing reference in an immutable struct. The query code is the code a
handle would have used.

Two simpler cases:

- **Only time varies.** A stage receives `t`, so a grid read at the
  simulation's time needs no signal: `wind(w.wind_grid, position(x), t)`.
- **A choice among datasets.** The consumer holds them all and a signal
  carries an enum.

  ```julia
  @enum Region alps pyrenees
  struct Leg{F} <: AbstractComponent
      terrains::NTuple{2,F}
  end
  y_feedthrough(leg::Leg, (; u, x)) =
      (; contact = ray_intersect(leg.terrains[Int(u.region) + 1], wheel_point(leg, x), down))
  ```

**Swapping the model** changes a pair, the state type on the wire and the
object on the consumer. A mismatched pair has no `wind` method, so the
build's probe refuses it with both types named. The probe cannot catch two
different grids of one type in two consumers.

## 5. A label is an enum

```julia
@enum GearPhase airborne touchdown rolling

m_init(::Gear) = (phase = airborne,)
y_types(::Gear) = (phase = GearPhase, …)
y_state(::Gear, (; x, m)) = (phase = m.phase, …)
```

- The set of values is closed and declared, so a typo fails where it is
  written.
- A consumer compares with `u.phase == rolling`.
- For a plot or a table, `Symbol(phase)` and `string(phase)` give the name,
  and `Int(phase)` the number.
- Enum names are constants of their module. Two enums in one module cannot
  share a value's name.

## 6. A function is a callable struct

A gain schedule that a supervisor adjusts is parameters plus a rule. Give
the parameters a declared type and the rule a call method.

```julia
struct GainSchedule{T}
    k0::T
    k1::T
    q_ref::T
end
(g::GainSchedule)(q) = g.k0 + g.k1 * (q / g.q_ref)

y_types(::Scheduler) = (law = GainSchedule{Float64},)
u_types(::PitchLoop) = (law = GainSchedule{Float64}, q = Float64, e = Float64)
x_deriv(::PitchLoop, (; u, x)) = (x = u.law(u.q) * u.e - x.x,)
```

The struct does not subtype `Function`. The consumer's call is unchanged.
The walk opens the struct, so `k0` and `k1` reach a linearization and a
read can address them.

- **A choice among several laws at run time** is an enum beside the
  parameters. A function type could never do this, since each function has
  its own type and a cell has one.

  ```julia
  @enum LawKind linear saturating
  struct Law{T}
      kind::LawKind
      a::T
      b::T
  end
  (l::Law)(q) = l.kind == linear ? l.a + l.b * q : clamp(l.a * q, -l.b, l.b)
  ```

- **A plain named function** is a choice made at build. Hold it on the
  component.

  ```julia
  struct Shaper{F} <: AbstractComponent
      f::F
  end
  y_feedthrough(s::Shaper, (; u)) = (y = s.f(u.x),)
  ```

## 7. Optional values and short lists

A struct with a field of type `Union{Nothing,Float64}` is not a bits type.
Carry a flag beside the value, or use `NaN` where the consumer treats it as
absent.

```julia
struct AltitudeFix
    valid::Bool
    alt::Float64
end
```

A list whose length varies becomes a static array of fixed capacity and a
count. The capacity is a design decision, as it is in flight software.

```julia
struct Plan
    n::Int
    waypoints::SVector{16,SVector{2,Float64}}
end
```

## 8. Bulk data that itself evolves

A field whose bulk state changes, such as soil that deforms under a wheel
or a map that a sensor builds, has no small varying part to send. It cannot
be frozen instance data either. Three shapes remain.

**One component.** The field and its consumer become one primitive, which
owns the data as state and queries it freely. This is right when the
queries range over the whole field, as a planner's search over a map does.

**A patch by wire.** The consumer sends its position, and the field returns
a small fixed stencil around it. The consumer iterates inside the patch.

```julia
u_types(::SoftSoil) = (wheel = SVector{2,Float64},)
y_types(::SoftSoil) = (patch = SoilPatch,)       # origin, spacing, SMatrix{5,5} of heights

function y_feedthrough(leg::Leg, (; u, x))
    p = wheel_point(leg, x)
    for _ in 1:8
        p = step_contact(u.patch, p)
    end
    (; contact = p)
end
```

This works when the queries stay near a point known in advance. It is how
co-simulation usually couples a field solver to a body.

**Query by wire.** A primitive takes a position and returns the value
there. It has two limits. Its interface depends on the number of consumers,
as one instance per consumer or as a vector of positions. And a consumer
cannot query inside its own computation, so a search that picks its next
point from the last answer needs one sweep per query.

**What not to do.** Two components can share a mutable grid as instance
data, one writing and the other reading. The build does not look inside an
instance, so nothing refuses it. It is outside every guarantee.

- No wire relates the two, so nothing orders the read after the write.
- The grid is in no store, so a checkpoint does not capture it.
- A device that reads it races the writer.
- A linearization does not see the coupling.

<!-- citation link definitions — generated by tools/linkify.jl; do not edit -->
[s4-1]: ../spec.md#41-immutable-value-semantics
[s4-3]: ../spec.md#43-table-mechanics-and-port-granularity
[s4-4]: ../spec.md#44-function-valued-signals-environment-access
[s7-3]: ../spec.md#73-discrete-state-modes-and-workspace
[s8-2]: ../spec.md#82-the-declaration-inventory
