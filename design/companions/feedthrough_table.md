# The feedthrough table: the two margins, the remedy by case and a worked example

*A companion record, not normative text. The ground truth is `design.md`
[§5.2][s5-2] (the bundles), [§5.3][s5-3] (what each stage may see), [§5.4][s5-4] (artificial loops)
and [§8.2][s8-2] (the input contract), with decisions [D-006][d-006], [D-493][d-493] and [D-500][d-500]. If this
document and the design document ever disagree, the design document wins. It was
written on 2026-12-02, when the mark on a no-feedthrough input was ruled, to
keep the picture behind the two declarations and one small model that needs
both.*

A component declares its instantaneous dependence in two ways. It returns a
port from `y_state`, or it wraps an input in `NoFeedthrough`. Section 1
draws the table both declarations belong to. Section 2 says why one cannot
stand in for the other. Section 3 turns the remedies for an artificial loop
into a decision. Section 4 works a body whose two loops take one declaration
each. Section 5 says what a wrong declaration costs.

## 1. The table and its margins

A component's instantaneous dependence is a table, with its ports as rows
and its inputs as columns. A cell is filled when that port reads that input
within the instant. A discrete PID controller with a tracking input reads
its reference `r` and its measurement `y` for its command `u`, its
unclamped command `u_raw` and its saturation code. It reads the tracking
input `v` in its integral law alone.

| | `r` | `y` | `v` |
|---|---|---|---|
| `u` | ● | ● | |
| `u_raw` | ● | ● | |
| `saturated` | ● | ● | |

The column of `v` is empty. A port that reads no input has an empty row, as
the velocity of section 4's body does.

Asking an author for every cell would be exact and tedious. The design
declares the table's two margins instead.

| Declaration | Says | Enforced by |
|---|---|---|
| a port returned from `y_state` | its row is empty | `y_state`'s bundle has no `u` |
| `NoFeedthrough` on an input | its column is empty | `y_feedthrough`'s `u` omits the face |

The build presumes every other cell filled. Those are the cells where a
`y_feedthrough` port meets an unmarked input.

One rule covers both margins. A stage depends on exactly the inputs its
bundle carries ([§5.3][s5-3]). `y_state`'s bundle carries none. `y_feedthrough`'s
carries the unmarked ones. A `y_feedthrough` whose inputs are all marked is
a `y_state` under another name, and it is legal ([§8.2][s8-2]).

## 2. Why the margins are not interchangeable

The sweep visits a component once per output function. A mark changes what
a function receives, not how many visits its component gets.

- A port that needs a late input needs a second visit, which is the second
  stage. A rigid body's acceleration needs the force, and the force needs
  the body's velocity first.
- A late input that only the update law reads needs no extra visit. The mark
  says so. The PID's integral term needs `v`, and no port does.

What neither margin declares is an empty cell inside the presumed block.
Two `y_feedthrough` ports that each read a different input, cross-coupled
through a neighbor, still close a cycle. [§5.4][s5-4] gives that case its two
remedies, the re-factoring and the split.

## 3. The remedy by case

The build refuses a cycle and passes no verdict on it ([§13.8][s13-8]). The author
decides, in this order.

1. The port should depend on the input within the instant, all the way round
   the loop. The loop is real, and the cure is a state or a delay ([§5.5][s5-5]).
2. Otherwise some member's port on the loop does not use its input on the
   loop. That member's code places it in one of three cases.
   - The port uses no input. Return it from `y_state`.
   - No output stage reads the input. Mark it `NoFeedthrough`.
   - Neither holds. Re-factor the wire away, or split the component ([§5.4][s5-4]).

## 4. A body with two loops

A body carries its velocity and its fuel mass. It publishes the velocity
and the acceleration. An aerodynamics component returns the force from the
velocity. A gravity-fed tank drains at a rate set by the acceleration.

```julia
struct Aero <: AbstractComponent; k::Float64; end
x_init(::Aero)  = nothing
u_types(::Aero) = (v = Float64,)
y_types(::Aero) = (F = Float64,)
y_feedthrough(c::Aero, (; u)) = (F = -c.k * u.v * abs(u.v),)

struct Feed <: AbstractComponent; k::Float64; end
x_init(::Feed)  = nothing
u_types(::Feed) = (a = Float64,)
y_types(::Feed) = (flow = Float64,)
y_feedthrough(c::Feed, (; u)) = (flow = c.k * abs(u.a),)

struct Body <: AbstractComponent end
x_init(::Body)  = (v = 50.0, m = 10.0)
y_types(::Body) = (v = Float64, a = Float64)

vehicle() = Group((body = Body(), aero = Aero(0.3), feed = Feed(0.01));
    local_wires = ("body/v" => "aero/v",  "aero/F"    => "body/F",
                   "body/a" => "feed/a",  "feed/flow" => "body/flow"))
```

The wiring closes two loops through the body, and neither is real. The
body's table has an empty row and an empty column.

| | `F` | `flow` |
|---|---|---|
| `v` | | |
| `a` | ● | |

**One output function, with the mark.**

```julia
u_types(::Body) = (F = Float64, flow = NoFeedthrough{Float64})

y_feedthrough(::Body, (; x, u)) = (v = x.v, a = u.F / x.m)   # u is (; F)
x_deriv(::Body, (; y, u))       = (v = y.a, m = -u.flow)
```

The mark removes the edge from `feed`. The `aero` loop stays, since `v`
comes out of the function that waits for `F`. Marking `F` as well would
withhold the force from `y_feedthrough`, which could then not compute `a`.

**Two output functions, no mark.**

```julia
u_types(::Body) = (F = Float64, flow = Float64)

y_state(::Body, (; x))          = (v = x.v,)
y_feedthrough(::Body, (; x, u)) = (a = u.F / x.m,)
x_deriv(::Body, (; y, u))       = (v = y.a, m = -u.flow)
```

The `aero` loop is gone, since consuming a stage-1 port adds no edge. The
`feed` loop stays, because the build presumes that `a` reads `flow`.

**Two output functions, with the mark.**

```julia
u_types(::Body) = (F = Float64, flow = NoFeedthrough{Float64})

y_state(::Body, (; x))          = (v = x.v,)
y_feedthrough(::Body, (; x, u)) = (a = u.F / x.m,)           # u is (; F)
x_deriv(::Body, (; y, u))       = (v = y.a, m = -u.flow)
```

Both loops are gone. The sweep runs `body` stage 1, then `aero`, `body`
stage 2 and `feed`. The derivative reads this instant's `flow`.

| Scenario | `aero` loop | `feed` loop | Builds |
|---|---|---|---|
| one function, mark | refused | cured | no |
| two functions, no mark | cured | refused | no |
| two functions, mark | cured | cured | yes |

## 5. What a wrong declaration costs

Both margins are enforced through the bundle, so neither is a promise the
framework trusts ([D-500][d-500]).

- A mark on an input that `y_feedthrough` reads. The stage's `u` lacks the
  face, and the read throws a `BundleFieldError` with the reason
  `:no_feedthrough`. The build's probe catches a read on the path it runs. A
  read on another branch stops the run at the first evaluation that takes
  it, as a `StepError` naming the component and the stage.
- A missing mark. The build keeps the edge and refuses the cycle, and the
  message names the mark among its exits ([§13.8][s13-8]).

No wrong mark yields a wrong value in silence. Not every wrong mark fails at
build. The library's four controllers are the marks' first users, and
`pid_anti_windup.md` and `lqr_tracker.md` say which inputs each marks and
why.

<!-- citation link definitions — generated by tools/linkify.jl; do not edit -->
[d-006]: ../log.md#d-006--two-stage-structural-feedthrough-via-h_xh_xu
[d-493]: ../log.md#d-493--drop-the-cycle-classification-and-the-feedthrough-tracer
[d-500]: ../log.md#d-500--mark-an-input-that-no-output-stage-reads-with-nofeedthroughp
[s13-8]: ../design.md#138-cycle-diagnosis
[s5-2]: ../design.md#52-two-stage-outputs-signatures-bundles-and-the-hand-off-laws
[s5-3]: ../design.md#53-structural-feedthrough-stage-roles-execution-order-and-step-boundaries
[s5-4]: ../design.md#54-artificial-loops-and-the-escape-hatch
[s5-5]: ../design.md#55-algebraic-loop-policy-reject-at-build-time
[s8-2]: ../design.md#82-the-declaration-inventory
