# Notes: the selector family takes one shape

The record of the increment that conforms the code to D-517. The user and
the coordinating session settled the design on 2026-12-11, and the docs
commit `dc3d021e` carries it in §14.4, §14.9, §14.10 and the log. This file
takes what those do not carry: the rulings made on the way, the seams the
prototype reads, the state, and the scratch.

## 1. What is settled

D-517 states the position and its rejected alternatives. In short:

- five selectors of one shape, `(path, leaf = "")`, the path always written
  and the empty path naming the level the read stands at;
- `get_state`, `get_deriv` and `get_mode` on a primitive alone;
- `get_input` and `get_output` on a primitive's ports or an assembly's
  faces, with `get_input_face` and `get_output_face` retired;
- a name asked on the wrong side refused as `:input_not_output` or
  `:output_not_input`, with the other selector at the same address in hand
  and no producer in the payload;
- the integration read as a `get_output` with the empty path.

The user ruled the mirror refusal on 2026-12-11. The alternative was a
plain miss on both sides, and D-517 records why it lost.

## 2. The size, counted at `dc3d021e`

Occurrences of the retired names, by `rg -o`:

| Where | `get_input_face` | `get_output_face` | `GetInputFace`, `GetOutputFace` |
|---|---|---|---|
| `src/` | 26 | 23 | 28 |
| `test/` | 160 | 100 | 0 |
| `examples/` | 17 | 2 | 0 |
| `docs/src/` | 16 | 5 | 2 |
| `design/companions/` | 6 | 25 | 0 |
| `README.md` | 0 | 0 | 0 |

No `get_input` or `GetInput` exists in `src/`, `test/`, `examples/` or
`docs/src/` at that tip, so the new names collide with nothing. The
inspector's repository uses neither face selector outside its design
records, so no pin bump is expected.

## 3. Seams the prototype reads

D-517 leaves these open, and the prototype takes a reading on each for the
readings round.

1. **The plain-miss reasons.** A missed input is `:unknown_root_input` at
   the root and `:no_input_face` below it. A missed output is `:undeclared`
   at a primitive and `:unknown_output_face` at an assembly.
   `:unknown_root_input` is shared with the write side of §11.3.
2. **The side a `:port_shape` refusal names**, `:input_face` beside
   `:output_port` today.
3. **The messages** that name a retired selector, among them the store
   selectors' `:assembly_path`.
4. **The tutorial's prose** where a page explains a spelling the new family
   changes, such as the leaf's path in `docs/src/tutorial/autopilot.md`.
   The renames there are mechanical, and a change of prose is the user's.

## 4. State and scratch

- Stage reached: the docs commit is in, and the prototype is launched from
  the tip that adds this file.
- The worktree is `/Users/miguel/.julia/dev/Redstone.jl-worktrees/selector_family`,
  on the branch `proto/selector_family`.
- The prototyper's notes are
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/selector_family_notes.md`,
  and its probes are under
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/selector_family_probes/`.
