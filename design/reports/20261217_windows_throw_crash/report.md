# The silent Windows crash of the suite, 2026-12-17

CI run 49898545128, at `5acc20a1`, failed on Windows. The worker running
`lifecycle` died with exit code 3221225477 (`0xC0000005`, an access
violation), no test failed and Julia printed nothing. This report records the
cause found in Julia, how far it explains that run, and what was tried.

Pinned: Julia 1.13.5 unless a version is named, Redstone at `5acc20a1`, the
`windows-latest` runner of 2026-12-16. Everything ran on GitHub's runners, on
temporary branches since deleted. The probes are in `probes/`.

## Summary

**Julia can die silently on Windows when a garbage collection meets a
`throw`.** A plain-Julia script of 15 lines, `probes/mwe.jl`, crashes within
20 s on 1.12.7, 1.13.5, 1.14.0-beta2 and 1.15.0-DEV.1317, in 16 runs of 16.
1.11.9 survives it.

**A handler that takes the fault before Windows walks the stack cures the
script**, in 16 runs of 16. That is the approach of JuliaLang/julia#62434,
open since 2026-07-20.

**The CI failure is very likely this crash, and that is not proved.** One
`lifecycle` process crashed the same way in the hunt, but its dump does not
show which frame began it. No run could bring the crash about in Redstone's
own code at will.

**Nothing found implicates Redstone.** The yield of D-535, the log's mapped
storage and the stepper's move were not each tested apart.

## 1. The mechanism

1. A collection protects a page, the safepoint. A thread that reads it
   faults, and Julia's handler makes the thread wait.
2. On Windows the handler is found by walking the stack from the fault.
   Julia registers each compiled function as an address range, from which
   the walk finds the caller and the handler.
3. `jl_throw` reads the safepoint. Its caller is the function that threw.
   When the `throw` ends that function, the return address is the first byte
   past its range. The walk then finds no function, or the next one.
4. The walk goes on from a wrong frame. Where it fails, Windows ends the
   process before any handler of Julia's runs, so nothing is printed.

What supports it:

- Every dump of a 1.12, 1.13.5 or 1.14 script crash with a readable origin
  faults in `ijl_throw` on a page that is committed, allocated read-only and
  now without access, during a collection. Others fault inside Windows' walk,
  at `ntdll!RtlpUnwindPrologue+0x11a`, again and again until the stack ends.
  One died in `ntdll!_GSHandlerCheck` with the throw below it.
- `probes/unwind.jl` asks Windows for the entry of each return address. A
  `throw` that ends its function has none, or the next function's.
- The same code with an instruction after the throw (`grow_inside` in
  `probes/probe.jl`) has an entry of its own. It crashed in 0 runs of 18,
  where the original crashed in 18 of 18 (1.12, 1.13.5, 1.14.0-beta2).

A return address past the range is not enough. Other throws with one
survived 60 to 120 s of the same pressure. The walk may recover by what lies
on the stack, which is a guess. Julia 1.10 and 1.11 have such throws and
survive, and 1.11 reads the safepoint there too. What changed in 1.12 was not
found.

On nightly the fault is wider. Of four dumps at `1.15.0-DEV.1316`, one began
in a throw and three in Julia's compiler, all on the safepoint page. The
early handler cures those runs too.

## 2. Reading an exit code

| What happened | Exit code | Output |
| --- | --- | --- |
| a bad read in Julia code | 1 | Julia's report, `EXCEPTION_ACCESS_VIOLATION` |
| the crash of this report | 3221225477 (`0xC0000005`), twice 3221226505 (`0xC0000409`) | none |

Julia's handler prints and exits with 1. A raw NTSTATUS code means that the
process died before the handler ran.

## 3. The SIGINT crash of October

`../20261016_ctrlc_julia_114/report.md`, section 5, found the same silent
death after `raise(SIGINT)` and a throw. It is the same fault. SIGINT arms
the same kind of page, and on 1.13.5 both stop at one instruction,
`libjulia-internal.dll+0x4db93`. The early handler cures it too. That report
expected no crash on master. Its SIGINT case is indeed gone there, but a
collection still crashes it.

## 4. `lifecycle` and Redstone's own throws

| What ran on Windows | Crashes |
| --- | --- |
| `lifecycle` once per process, 204 processes | 0 |
| `lifecycle` repeated, 17 processes, about 8600 passes | 1 |
| the same beside frequent collections, 12 processes, 1018 passes | 0 |
| the same with the early handler, 12 processes, 1166 passes | 0 |
| refused `init!`, `run!`, `overlay!` and `step!` beside a live run, about 300 million | 0 |

The one crash ended with the raw code and no output, 1 to 2 s into the second
pass. One thread waited for the world to stop, three had stopped, and the main
thread was in the recursion at `RtlpUnwindPrologue+0x11a`. The debugger
printed the newest 80 frames, so the origin is lost. The testset is unknown
too, since its name was still in a buffer.

The last three rows prove little. Few faults fell outside waiting threads:
the handler counted about 60 a minute in the refusals, against 300000 in the
script.

## 5. What follows

- **CI is left as it is.** The crash has one occurrence in the CI history
  since the setup in October. `36b30ddb`, which holds the same code, passed.
  A job that dies this way is rerun.
- **If it recurs**, the driver could retry a file once when its worker dies
  with a raw `0xC0000005`. The price is that a silent crash of another cause
  would be retried too.
- **Upstream**, #62434 describes the fault as one under a debugger. It also
  ends ordinary programs.

## 6. The probes

| File | What it does |
| --- | --- |
| `mwe.jl` | the short script; `julia -t 4 mwe.jl` |
| `handler.jl`, `veh.c` | the early handler, loaded with `-L handler.jl`; built by `gcc -shared -O1 -o veh.dll veh.c` |
| `run.jl` | the short script four times with and without the handler |
| `probe.jl` | the cases of section 1 and the two controls |
| `unwind.jl` | Windows' entry for each return address |
| `lifecycle.jl`, `refusals.jl` | section 4; `lifecycle.jl` is the version with collections |
| `supervise.jl`, `dumps.ps1`, `WindowsCrash.yml` | the runs, the reading of the dumps and the workflow, as last pushed |

The harness expects the probes in a `.crash/` folder at the root of the
repository. `SetErrorMode(0)` turns back on the crash dumps that libuv turns
off. The dumps stayed on the runners, since they can hold the environment.
