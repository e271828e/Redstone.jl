# Redstone under Julia 1.14.0-rc2, 2026-12-29

What broke when the suite ran under the release candidate, what was done about it, and
how the two versions compare in speed. The report also corrects the first timings, which
Julia 1.14's new cache of native code had made far too low.

Pinned: Julia 1.13.5 and 1.14.0-rc2, macOS 27.0.1 on an Apple M4, master from `62568e39^`
to `f9aa8bed`. Linux and Windows were seen through CI alone.

## Summary

- **The suite passes under 1.14** on macOS, Linux and Windows, with the default flags and
  with `--check-bounds=yes`, at `f9aa8bed`.
- **Three faults were ours to fix.** Five calls exposed the package image to other
  packages' methods, a test counted specializations that hold no code, and on Windows a
  refused mapping escaped as Julia's raw error.
- **CI also found a race in a test of the replay.** It is not tied to 1.14.
- **1.14 keeps native code on disk between processes.** A repeated first run then reads
  the cache and compiles almost nothing, so it must be timed with `JULIA_OBJCACHE=0`.
- **A first run takes 60 to 71% of its time under 1.13**, not the 19 to 30% first
  measured with the cache on.
- **A warm step takes 76 to 97% of its time under 1.13.** The cache does not bear on it.

## 1. The cache of native code

Julia 1.14 stores the machine code that the JIT compiles in `cache/v1.14/objcache-lmdb1`,
in the first depot. A later process that compiles the same code loads it instead. The
manual describes it under `JULIA_OBJCACHE`, and the value 0 turns it off. 1.13 has no such
cache.

It showed in the tests of `show`. One file took 1.5 s in some processes and 80 to 166 s in
others. Variants a little smaller or larger than the original were slow, which ruled out
a threshold on size. A fresh variant took 20 s in its first process and 1.4 s in a later one.

- A user gains from it: the second session on a model starts much faster than the first.
- CI does not, since its runners start with an empty cache.
- A benchmark that repeats a process times the cache. `design/tools/bench` now turns it off
  (`917d2f16`).

## 2. What failed, and the fixes

### Calls that other packages expose (`62568e39`)

A method that another package adds can invalidate compiled code that might have called it.
Under 1.14 five calls of the package were open to this, in `_check_transparent`,
`_typename`, `_staging_remedy`, `_origin` and `_species`. For example, `_check_transparent`
searched a tuple of field names with `in`, which calls `==` on values of unknown type. A
package that extends `==` then discarded it. The
calls now assert their types or go through `invokelatest`, as `code_rules.md` asks.

Compile time of a first session under 1.14, in seconds, with the cache off. The stand-ins
are the methods of `test_precompile.jl` that imitate other packages:

| tree | session alone | beside the stand-ins |
|---|---|---|
| before the fix, `62568e39^` | 0.11 | 0.81 |
| after it, at `c1be478c` | 0.11 | 0.11 |

With the cache on, the loss had read as 0.18 s beside 0.04 s. The true loss was 0.7 s a session.

`design/tools/count_discards.jl` still counts 0 to 53 functions discarded by each of twelve
real packages, much the same under both versions. They are mostly in the display code and
in `realize`. They were left, since `code_rules.md` accepts small losses.

### Specializations with no code (`f31bcf19`)

Under 1.14 a dynamic call that passes a new type to an unspecialized argument leaves a
specialization that holds no code. `specialization_counts` in `test_build.jl` counted
those as compiled. It now skips them.

### A refused mapping on Windows (`70fd0b61`)

A door maps the log and the trace through `Mmap.mmap` on Windows. When the system refuses,
1.13 throws a `SystemError` and 1.14 a `Base.IOError`. The doors catch the first, so under
1.14 the user met the raw error in place of `ArgumentInvalid` with the reason
`:reservation`. The Windows branch of `_mapped` now turns it into an `OutOfMemoryError`,
which the doors catch too. Three testsets failed before the fix and pass since.

### A race in a test of the replay (`f60512f6`)

"live staging into the harness is discarded on its own cell" failed once, on Linux under
1.14. Its device staged without pause. A step skips a cell that a stage is still writing, by
design, so a device suspended in the middle of a stage hides its batch from every step. The
halt then reports it. Holding the cell through a replay gave the same failure, with the
discard reported once and the trajectory unchanged. The device now waits for a snapshot after
each stage.

## 3. The tests of `show` (`f9aa8bed`)

`test_show` held 24 testsets in one function of 9 800 basic blocks. Inference and Julia's
optimizer took about 1.3 s of its compile, and LLVM nearly all the rest. That part grows
much faster than the size of the function. In seconds, the mean of two runs with the cache
off:

| `test_show` | 1.13.5 | 1.14.0-rc2 |
|---|---|---|
| one function | 33.6 | 70.1 |
| six functions | 14.7 | 14.4 |
| one function per testset | 8.5 | 6.9 |

The last form was kept, with the same assertions. In CI the file went from 76 to 96 s under
1.13 and 233 to 383 s under 1.14 to between 18 and 32 s in all eight jobs. Why LLVM
takes twice as long under 1.14 on the large function was not looked into.

## 4. Speed

First run, the median of 8 in seconds, with the cache off, on a quiet machine, the versions
alternating. The last column is the first measurement, with the cache on:

| model | 1.13.5 | 1.14.0-rc2 | ratio | ratio with the cache |
|---|---|---|---|---|
| `small` | 0.32 | 0.19 | 0.60 | 0.24 |
| `aircraft` | 0.37 | 0.26 | 0.71 | 0.30 |
| `repeated` | 0.66 | 0.46 | 0.70 | 0.19 |
| `distinct` | 2.13 | 1.35 | 0.63 | 0.23 |

The runs of one model lie within 5% of each other. This is one install of each version.

A warm step took 76 to 97% of its time under 1.13 over the eleven rows of `step`, each
marked by the tool, and allocated nothing under either (`results/bench_with_cache.txt`).
That was one install of each version, on a tree without the fixes. The rules ask for a
repeat on fresh installs.

## 5. What was not measured

- First runs and steps on fresh installs, the repeat that the rules ask for.
  `design/tools/bench` compares two trees under one Julia, so `harness/timings.sh` ran the
  two versions.
- The lateness of paced runs under 1.14.
- The documentation build and the coverage run under 1.14, and the tests of `examples/`.
- Whether 1.14 makes any workaround for 1.13 needless.

What changes when 1.14.0 is final is a bullet of `design/pending.md`.

## Files

- `results/cold.txt`: the figures taken with the cache off, and two with it on for contrast.
  `results/first_run.txt` holds each first run.
- `results/*_with_cache.txt`: the first timings, misleading for anything that compiles.
- `results/discards_*.txt`, `results/causes_stand_ins.txt`: what other packages discard
  after the fixes, and what each loss to the stand-ins came from before them.
- `harness/`: the scripts behind `cold.txt`. They run from the repository root with
  `--project=test`. `show_trial.jl` takes the path of a `test_show.jl` and a label.
  `timings.sh` names scratch paths of its session, so it is a record of the order and flags.
