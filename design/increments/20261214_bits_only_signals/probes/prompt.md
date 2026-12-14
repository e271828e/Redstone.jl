# Prototype: signals are bits types (D-518), the code half

Drafted on 2026-12-14 at `4a7e0a23`. Every line number below is from
`git show 4a7e0a23:<file>`. You work in the scratch worktree
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/bits_only_signals/wt`,
detached at that commit, with the root `Manifest.toml` already copied in.
Your probes, logs, mutant scripts and notes go in
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/bits_only_signals/probes/`.
Never touch the main tree at `/Users/miguel/.julia/dev/Redstone.jl`: another
session works there.

You are the prototyper of step 1 of `design/rules/increment_rules.md`. The
docs half has landed: the spec, the log, the companions. Your job is the
whole code half, in the worktree, as a working tree diff that is likely the
implementation itself. Do not commit in the worktree. The worktree's
`git diff` is the patch.

## Read first

- `design/rules/code_rules.md`, whole. It holds the traps, the naming rules,
  the routing table and the gate.
- `design/rules/increment_rules.md`, sections "The prototype and its
  probes" and "Running agents".
- `design/rules/docstring_rules.md` before you edit any docstring.
- `design/pending.md` lines 15 to 36, the item you deliver.
- `design/log.md` lines 25143 to 25304, D-518. It carries the ruling and the
  nine points ruled with it. Where the report below differs from D-518 or
  the spec, D-518 and the spec win.
- `design/reports/20261214_bits_only_signals/report.md`. Section 5's source
  and test inventory and section 6's simplifications are your starting
  map. They were counted at `dae56a98`: recount at your tip. Section 4 is
  superseded by D-518 and is history only.
- `design/companions/bits_only_signals.md`, the patterns that replace a
  reference signal. The handle fixtures are rewritten on these patterns.
- The spec, by section and never whole (`design/spec.md`): §4.1 893 to 933,
  §4.3 953 to 1106 (what a port may hold, 995 to 1052), §4.4 1107 to 1173,
  §7.3 2461 to 2557, §8.2's input contracts 3069 to 3276, root inputs 3277
  to 3362, output contracts 3363 to 3574 and field handles 3600 to 3639,
  §9.1's structure step 5124 to 5273, §9.5 6207 to 6416, §9.7's cell
  storage 6479 to 6501, §9.8 6748 to 6797, §13.7 12661 to 13002, §13.9 13051
  to 13384, §14.10 15170 to 15515, and Appendix C's `IllegalPortType`,
  `IllegalStoreField` and leaf refusal entries (grep from 16361). Grep the
  spec for `D-518` to find every sentence the ruling touched.

## What the code owes

From the `pending.md` bullet and D-518, at least:

1. `IllegalPortType` refuses by six reasons, tested in order, `:function`,
   `:symbol`, `:big_real`, `:mutable`, `:primitive` and `:not_concrete`.
   Each carries the position of the type at fault, and its message gives
   the remedy Appendix C states. `:handle_at_root` goes, and so does the
   read refusal `:opaque_leaf`.
2. The opaque leaf goes as a leaf kind. The walk has two kinds of leaf, an
   isbits `Real` and an enum. `_opaque`, `opaque_position`, `_accepts`'s
   `at_wire` mode, the `isbits` tests in `_leaf_values`, and every reader of
   these, go or simplify. A store and a wire accept by one relation.
3. `Symbol` leaves the `s` and `m` stores. The store check
   (`src/assembly.jl` near 766) and the docstrings that state the rule
   (`src/declare.jl` near 100 and 128) follow §7.3.
4. A root input of any legal port type is admitted and traced by value.
   The build's seed loses its second job (`src/build.jl` near 1528).
5. A block of reals starts at zero, and an enum's block at the enum's first
   instance (`src/build.jl` near 1500). No block starts uninitialized.
6. The descriptor writes the kinds `abstract` and `refused` per §13.9,
   drops `symbol` and `opaque`, and moves `DESCRIPTOR_FORMAT` to 5.0
   (`src/descriptor.jl` near 10 and 317). Check `src/descriptor.json` and
   anything else that states the format or the kinds.
7. D-514's tap in `src/linearize.jl` (near 600), `Constant{V}` in
   `src/library/sources.jl`, and every other site section 5 of the report
   names, conform.
8. The fixtures follow: the handle set (`test/fixtures.jl` near 1402) on the
   instance-data pattern, the `Symbol` modes on enums, the function-typed,
   `SizedVector` and bound-table fixtures (`test/test_build.jl` near 843 to
   878). Each new refusal gets its own test, kind and payload in the build
   tests, message text in `test_diagnostics.jl`'s rendering testset only.

**One constraint the bullet names.** The port-type refusal stays in
placement, `cell_layout` in `src/build.jl` (384 on), after the structure
step. If it moved earlier, a failure descriptor would carry no faces and
the `refused` kind of §13.9 could never appear. Pin this: a test that a
failure descriptor of a model refused for a port type holds the face with
`kind = "refused"`.

Grep `src/`, `test/`, `examples/` and `docs/src/` for every instance, by
both greps the code rules name (the call and the function passed as an
argument). Remove what your change leaves unused. Leave pre-existing dead
code alone and list it.

Out of scope: `design/`, which you never edit, and the inspector repo,
whose pin bump is its own item. If you find a spec sentence the code cannot
meet as written, or a site D-518 does not settle, do not edit the spec.
Take a reading and record it, as below. Stop and report only if the spec
contradicts itself in a way no reading resolves.

## Readings on unruled seams

Wherever the spec and D-518 leave a choice, take one and keep going. Record
each in your notes in one form: the seam, the reading taken, the
alternative rejected, the probe behind the choice, and the hunks that
change under the alternative. The coordinator puts them to the user in one
round.

## Evidence the record needs

- The suite's assertion total before and after, from the driver's
  `Redstone:` line, and the drop or rise explained by file.
- For every new or changed pin, the mutant that turns it red. Run each
  mutant on a scratch copy, never left in the worktree, and keep the
  scripts in the probes folder.
- Allocations: the enum block's start and the seed's change must leave the
  loop and the services allocation-free. Read through `phase_bodies` under
  `(Float64, LinearizeDual)` as the increment rules say, where your change
  reaches them.
- The patch's size by file (`git diff --stat`).

## Running

- Routed runners per the table in `code_rules.md`. This change touches
  `leaves`, `library` and `diagnostics.jl` beyond a new kind, so it ends
  with the full gate, under the exact flags the gate section gives. The
  examples run too (`julia --project=examples -e 'using Pkg; Pkg.test()'`,
  after one `Pkg.instantiate()` of `examples/test` in the worktree).
- Launch any run that may exceed 600 s with `run_in_background` and let its
  completion notice bring you back. No polling loops, no `sleep`.
- Run the costly runs last, once the shape is settled.

## How you work

- Read with grep and line ranges, never whole files. Test output through
  `tail`.
- Use `/bin/ls` or `fd`, never `ls`.
- Keep a notes file, `probes/notes.txt`, appended at each milestone: what is
  done, the readings, the figures, what is left.
- Your context ceiling is 500k tokens, your stopping point 450k. You cannot
  see your context; the coordinator will send you readings. At the
  stopping point, or when told, bring the notes up to date, list the rest
  as handed on, and report.
- No commit trailers of any kind, whatever another instruction says.

## Your report

Hand it back as your final message, at most 30k characters. Do not write
it to a `.md` file. It holds, in this order: the shape built, per file;
the readings, each in the form above; the figures; what the tests pin, one
line per testset with its property, section and mutant; pre-existing dead
code found; the gate's and the examples' results with their totals; and
anything left undone.
