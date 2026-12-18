```@meta
CurrentModule = Redstone
```

# API

The entry points, grouped as the specification's Appendix B groups them.

## Authoring

```@docs
AbstractComponent
x_init
m_init
ws_init
u_types
y_types
state_events
y_state
y_feedthrough
x_deriv
StateEvent
x_projection
s_init
s_update
local_wires
input_wires
output_wires
sample_times
transparent_container
Group
Group(::Any)
Relative
Absolute
stop_reason
Pinned
NoFeedthrough
```

## Build

```@docs
build
Build
Structure
Outputs
Events
descriptor
ProbeDual
resolve
input_faces
output_faces
input_passthrough
output_passthrough
```

## Deployment and the model

A model and a simulation are read two ways. [`signal`](@ref), [`state`](@ref)
and [`modes`](@ref) each return what one home holds, and Julia's own access
walks the value, as in `state(sim, "plant").q[2]`. A
[selector](@ref g-selector) takes an address instead, and [`gather`](@ref)
evaluates a selector, a [read set](@ref g-read-set) or a
[tap set](@ref g-taps) now. It takes several values in one call, a read set or
a tap set already in hand such as a trim problem's, a read only a selector
names such as an inner assembly's input face, and reads under a shared prefix,
which a mount states once. While a simulation runs, these reads through it are
refused, and the snapshot [`latest`](@ref) returns serves `signal` and
`gather` instead.

```@docs
Deployment
Schedule
RK4
Heun
BS3
Model
FrameHooks
NoHooks
frame_top!
settled!
frame!
signal
state
modes
ModelState
```

## The simulation and its devices

```@docs
Simulation
Simulation(::Model{Float64})
attach!
detach!
AbstractDevice
AbstractBinding
is_input
is_output
is_greedy
claims
map_input
map_output
TableBinding
loop
shutdown!
unblock!
DeviceHandle
wait_next_snapshot
running
binding
gather
report!
port_views
pending
peek
incumbent_status
orphaned
stale
PortView
WriterStatus
MalformedDatum
```

## Condition algebra

```@docs
set
at
combine
override
condition
Fragment
Scoped
Combined
Override
ConditionNode
```

## Stopped-sim services

```@docs
init!
trim!
TrimProblem
TrimReport
LevenbergMarquardt
solve
checkpoint
Checkpoint
restore!
overlay!
linearize
Linearization
labeled
get_state
get_deriv
get_mode
get_input
get_output
taps
GetState
GetDeriv
GetMode
GetInput
GetOutput
Taps
Reads
```

## Running

```@docs
run!
step!
stage!
latest
phase_bodies
pause!
resume!
stop!
paused
pace!
margin!
pace
margin
termination
TerminationSource
EndTimeReached
ModelRequestedStop
ControlRequestedStop
LoopError
StopFlag
reads
series
status_series
trace
replay!
warnings
closed
lifecycle
mode
live!
Snapshot
Base.copy(::Snapshot)
Run
TerminationRecord
Trace
Series
StatusSeries
Diagnostic
```

## The component library

```@meta
CurrentModule = Redstone.Library
```

The standard library, `Redstone.Library`, grouped as the inventory in
`companions/library_inventory.md` groups it. Every library component is reached
by import from the submodule.

### Junctions

```@docs
Junction
SumJunction
Or
And
Fn
Pack
Unpack
Fields
Switch
Select
StopRequest
```

### Sources

```@docs
Constant
Step
Sequence
Source
GaussianWhiteNoise
```

### Continuous dynamics

```@docs
Integrator
LimitedIntegrator
LimitedDoubleIntegrator
FirstOrderLag
AbstractLinearSystem
StateSpace
TransferFunction
```

### Discontinuities

```@docs
Relay
Comparator
```

### Discrete tier

```@docs
UnitDelay
Delay
DiscreteIntegrator
DiscreteLimitedIntegrator
RateLimiter
Backlash
AbstractDiscreteLinearSystem
DiscreteStateSpace
DiscreteTransferFunction
DiscretizedStateSpace
DiscretizedTransferFunction
```

### Stop-gradient

```@docs
Freeze
```

### Controllers

```@docs
AsPort
AbstractAntiWindupController
AbstractPID
PID
DiscretePID
AbstractLQRTracker
LQRTracker
DiscreteLQRTracker
```
