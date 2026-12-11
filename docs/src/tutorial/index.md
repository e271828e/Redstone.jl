# Introduction

The tutorial builds one model from scratch, a light aircraft in its plane of
symmetry, and grows it chapter by chapter. Each page shows its code whole,
beside the output the build of this site produced. The physics is stated,
not derived. Each result is checked against a hand estimate or a second
computation of it.

Every chapter ends at a name of the examples package,
`RedstoneExamples`, so you can start any chapter from the one before
without writing it. The package lives in the `examples` folder of the
repository. The diagrams are drawn by
[RedstoneInspector](https://github.com/e271828e/RedstoneInspector.jl), a
separate package. Add both beside Redstone:

```julia
using Pkg
Pkg.add(url = "https://github.com/e271828e/Redstone.jl")
Pkg.add(url = "https://github.com/e271828e/Redstone.jl", subdir = "examples")
Pkg.add(url = "https://github.com/e271828e/RedstoneInspector.jl", rev = "release")
Pkg.add("CairoMakie")
Pkg.add("ComponentArrays")
Pkg.add("ControlSystemsBase")
Pkg.add("StaticArrays")
```

1. [The aircraft](@ref): the aircraft as a component, run off trim.
2. [Trim](@ref): the controls that hold level flight.
3. [Linearize](@ref): the aircraft's modes and the integration step.
4. [A first loop](@ref): a pitch hold, designed in continuous time and deployed in discrete time.
5. [The autopilot](@ref): a cascade with its sensors and its actuators, at three rates.
6. [Hands on and off](@ref): an engage switch between the pilot and the autopilot, and an engage with no bump.
7. [Approach and touchdown](@ref): a descent to the ground, where the model stops the run.
8. [The flight, again](@ref): the flight replayed from its trace and branched from a checkpoint.
9. [A second controller](@ref): an LQR tracker beside the cascade, designed from the trim and the linearization, and a selection among three modes. Optional.
