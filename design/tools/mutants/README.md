# Running mutants

    python3 design/tools/mutants/run.py <set.py> [names...] [--jobs N]

A mutant is a fault put into the code on purpose, to see whether a test catches
it. The tool runs a set of them, or the named ones, six at a time or `N`. Each runs
in its own copy of this checkout, uncommitted changes included, and the
checkout itself is never edited. It runs on a Mac.

## Writing a set

A set is a Python file that defines `MUTANTS`. It lives in its increment's folder.

    MUTANTS = [
        dict(name="reclaim_no_lock", tests=["roster"],
             edits=[("src/roster.jl", "    @lock index.lock begin\n        plane.roster = roster",
                                      "    begin\n        plane.roster = roster")]),
    ]

| field | what it holds |
|---|---|
| `name` | a name of its own, which the results and the log carry |
| `edits` | each a file, the text to find and the text to put in its place. A fourth item says how many times the text occurs, where that is not once |
| `tests` | the test files that should catch it, by their names in `test/files.jl` |
| `script` | a Julia script, by its path from the set. It runs after the tests, or alone, for a fault that no test file shows, such as a memory ordering. It throws to report the fault |

Name the one or two files that should catch the mutant. Each more costs its whole
time wherever the mutant survives.

## What a run does

1. It checks every edit against the checkout and lists all that do not fit.
2. It runs each test file and script that the set names on the unmutated tree.
   If one fails there, it stops, since that test would catch everything.
3. It runs the mutants under `--check-bounds=yes`, so that a wrong index throws.
   Each stops at its first failure. One that takes a minute more than three times
   its expected time is killed.

The package's precompile workload is off, which saves time and half the memory,
except for a mutant that `precompile` tests.

The same command goes on after a stop. It reuses the mutants caught and survived,
as long as the code, the manifest and the tool stay as they were. A change under
`design/`, the set included, runs only the mutants it changes. A second run on the
machine waits for the first to end.

## Watching it

`~/.cache/redstone-mutants/progress.txt` always shows the current run: the mutants
done, those running, and about how long is left. To keep it on screen:

    while sleep 1; do clear; command cat ~/.cache/redstone-mutants/progress.txt; done

## Reading the verdicts

| verdict | meaning |
|---|---|
| `caught` | a test failed, the one whose file and line follow. Check that it is the test meant to fail |
| `survived` | everything passed. A test is missing, or the mutant changes nothing that matters |
| `never ran` | the mutated package or the tests did not load. The mutant says nothing, so write it again |
| `hung` | it was killed for its time. The log says where it stood, and the reader judges |
| `died` | the process crashed or left early. The reader judges |

The tool exits with 0 only if every mutant is caught. Logs are in the folder it names
at the end, one a mutant.

As an example, the 18 mutants of `20261221_exact_staging` took about 5 min on an
Apple M4, where they had taken 28 min one after another. One of them takes over 3 min
because its own test waits for 2. Six at once hold about 6 GB. With other work on the
machine, lower `--jobs`.
