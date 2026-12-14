# Brief: cut the source comments to the comment rules

Repository `/Users/miguel/.julia/dev/Redstone.jl`, branch master. Your prompt
names your roster, the source files you own. The brief cites no line numbers,
so it holds at any tip.

The source files carry about one comment line for every two of code. Most of
it restates the code, the spec or the log. `code_rules.md` now rules what a
comment may be, and this sweep brings every file under `src/` to it. You change
comments and the docstrings of unexported names. You change no code.

## Read first

1. `design/rules/code_rules.md`, its "Comments" section, whole. It is the rule
   set. Then its "Authoring caveats" section, the "Source" list: a comment that
   retells one of those caveats shrinks to the hazard and a pointer.
2. `design/rules/docstring_rules.md`, rules 3, 32, 33 and 34 only.
3. `design/rules/spec_rules.md`, its "Sentences" section. Every sentence you
   write follows it.
4. `docs/src/api.md`. The names in its `@docs` blocks are the API. Every other
   name is unexported.

Read your source files whole. Read nothing else whole.

## The job

Take every `#` comment and every docstring of an unexported name in your
files, sentence by sentence, through these questions in order. The first that
answers yes decides.

1. **Is it false on the face of the code?** Where the code in your file shows
   the truth, correct the clause, carry on through the questions and report
   it. Where it does not, leave the whole comment as it is and report it.
2. **Does the code under it say the same** to a reader who knows Julia and the
   spec's vocabulary? Delete it.
3. **Does it retell the spec or the log**, what a section rules or why a
   design is as it is? Delete it. Its citation stays, on the tag. A one-line
   body comment that marks where a cited rule is enforced may stay as a label.
4. **Is it history or defense**, what the code did before, which increment or
   ruling changed it, why it is not a defect? Delete it.
5. **Does the file say it elsewhere**, an API docstring included? Keep one
   home and delete the others, or make them a pointer, as ``(see `_walk!`)``.
6. **Would an editor of this code likely get it wrong without the sentence?**
   It is a trap. Keep it, cut to the hazard, three lines at most per trap.
7. **Does a caller need it and the signature not say it?** It belongs in a
   one-sentence docstring. The three usual cases are a return shape the
   signature hides, whether a check collects into `diags` or throws, and an
   argument whose name does not say what it holds.
8. Otherwise delete it.

Expect to delete most of what you read. Where you cannot tell a trap from
narration, keep it as a trap of three lines at most. A reviewer reads your
deletions for a lost trap, and a tool measures what you kept, so an honest
doubt costs little.

## What each thing becomes

- **A definition** ends up with, in this order and each optional: a
  `# Design:` tag, trap comments, a one-sentence docstring, the code. Nothing
  sits between a docstring and its definition.
- **The tag** is `# Design: §8.5, Appendix C, D-211, `name.md`.` and no prose:
  sections ascending, then appendices, then entries ascending, then companion
  files, a full stop, wrapped at 80 columns under `# `. A definition with no
  tag gains one when a deleted sentence leaves a citation behind. A citation
  from a body comment you delete goes to the tag of the enclosing definition,
  and one from prose under a banner goes to the banner.
- **An API docstring** stays byte-identical. The `# Design:` block above it is
  yours: its citations stay, a trap stays as a comment, the rest goes.
- **An unexported docstring** is one sentence with no citation, as
  `"""The class of `comp` at `path`."""`. The one-line form runs to 92
  columns at most, and a longer sentence takes the block form, wrapped at 80.
  A name whose signature tells a caller enough takes none, so delete the one
  it has. A type or a constant table usually keeps one. A trap inside a
  docstring moves to a comment above it. A method of an API function, or of a
  Base function, takes no docstring.
- **A `#` description above an unexported definition** follows question 7. It
  becomes a docstring or it goes.
- **A section banner**, `# --- name (§8.5) ---`, stays one line with its
  citations. The prose under it goes through the questions like any other.
- **The file header** takes six lines at most, for what the file holds and
  where its neighbours begin, with its citations.
- **A phase label** in a long body is one line. A trailing comment on a field
  or a line stays unless a question removes it.

Three worked cases, from files that may not be yours.

A narrated function. The eight lines above `_nominal` in `build.jl` retell its
ten-line body and cite §9.1, §9.3, D-253 and D-259. Its return is three values
the signature hides. It becomes:

```julia
# Design: §9.1, §9.3, D-253, D-259.
"""
Run the nominal evaluation and return its `Outputs`, its `Events` and the
`Float64` activation.
"""
function _nominal(structure::Structure)
```

A one-liner under six lines of design. `_frozen(tier, T)` in `build.jl` says
what it tests in its name and its body, and "frozen" is the spec's word. The
six lines become the tag alone, with all their citations and the companion
file.

A docstring that hides a trap. `CursorFn` in `executor.jl` becomes:

```julia
# Design: §13.4.
# An enum, since a `Symbol` field holds a reference, which Julia writes with
# an ordered atomic store the compiler neither merges nor drops.
"""The function a dispatch runs, as the cursor holds it."""
@enum CursorFn::Int FN_NONE FN_Y_STATE …
```

## Constraints

- **Comments and unexported docstrings only.** No code, no API docstring, no
  `COV_EXCL` marker, no test, no file off your roster. Other agents edit other
  files in this working tree while you work.
- **No git command that writes.** No `add`, `commit`, `stash`, `checkout` or
  `restore`. `git diff -- <file>` and `git show HEAD:<file>` are how you read
  your own change.
- **Change no fact.** Every sentence you write comes from the comment it
  replaces or from the code under it. You run no probe. You may read an
  excerpt of another file to check a trap you keep.
- **A file's citations are a fixed set.** Every `§`, `D-` and `Appendix`
  citation in a file before your edit is in it after, and none is new.
- **A pointer's home keeps its hazard.** Before you cut a comment on or in a
  definition `X`, run ``rg -n 'see `X`' src test``. If another site points
  there, the hazard stays stated at `X`. The closure trap's home is `_walk!`
  in `structure.jl`, and `probe_stage1` in `build.jl` for the probes. The
  agent that owns each states there, from the authoring caveat, that a
  closure created per component never captures the instance.
- **The admitted long comment stays.** The comment above `_advance!` in
  `sim.jl` is untouched.
- **In `diagnostics.jl`, a kind's docstring keeps its sentences.** A kind is
  a struct under `Diagnostic`. Its citations move to a `# Design:` tag above
  it and its text stays, whatever its length, since the exported-name audit
  decides whether the kinds are API. A docstring that opens
  `"§6.1, §13.3: a path that …"` becomes that tag and
  `"""A path that …"""`. Every other docstring and every `#` comment in
  the file follows the ordinary rule.
- **Wrap what you write at 80 columns**, and rewrap nothing you did not
  change. A deleted block leaves one blank line between definitions.
- Use `/bin/ls` or `fd`, never `ls`.

## The checks

Both from the repository root, for each file, until both print `OK`. You run
no test: the first check proves the code is unchanged.

    julia --startup-file=no design/reports/20261214_comment_cleanup/sweep_check.jl src/<file>.jl
    julia --startup-file=no design/tools/comment_check.jl src/<file>.jl

The first compares your file with `HEAD`: the code, the API docstrings and the
citation set. The second prints every comment block over three prose lines,
every header over six and every unexported docstring over two lines or with a
citation. A line it prints that you judge right to keep is reported, never
silenced.

## Hand back

Your final message, under 30,000 characters, in this order. Write no report
file.

1. Per file: comment lines before and after, from
   `rg -c '^\s*#' <file>` and the same on `git show HEAD:<file>`, and the last
   line of each check.
2. **Dropped reasons.** Every sentence you deleted that gave a reason for a
   design choice and had no citation in its block. One line each, the
   definition it sat on and the sentence. These are triaged into the log.
3. **Suspected false comments**, each with the code that contradicts it.
4. **Lines the second check still prints**, each with your reason.
5. **Where this brief left you guessing**, ten lines at most.
