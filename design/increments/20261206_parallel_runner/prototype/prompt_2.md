The user ruled on your readings. Readings 1–7 and 9 stand as built, including the REDSTONE_TEST_WORKERS override. One revision round in the same worktree, then a short report.

1. **Reading 8 reversed.** Workers keep threaded BLAS: pass `enable_threaded_blas = true` to `addprocs`. Reason: the same as reading 3, the gate changes nothing about what a file runs under that it need not. Extend `flags_probe.jl` to print the worker's `BLAS.get_num_threads()` next to the driver's and confirm they match. If your `code_rules.md` draft says anything about BLAS, align it.
2. **`runonly`'s docstring**: replace "about 30 s" with the measured figure, about 55 s. The P13 finding (bare `julia` gives `1,0`) is not yours to fix: leave that sentence of `code_rules.md` alone.
3. **The driver's pins.** The suite cannot test its own driver, so the driver's behaviours get pinned by one reproducible script, `parallel_runner_probes/driver_checks.sh`. It plants each fault in a scratch copy (`cp -R` of the worktree's `test/` into a temp dir, or plant-and-`git checkout` with a trap that always restores). Each check prints PASS or FAIL on one line, and every driver run is bounded by a timeout. The checks:
   - a planted `@test false` in one file: exit status 1, a `Failed: <file>` line, and the summed counts showing 1 failed;
   - a planted `_exit` in one file among several: one error naming the file, the other files still run, exit 1, no hang;
   - a misspelled file name: refused before any worker starts, exit nonzero;
   - flags from inside a worker: the gate's flags, the thread layout and the BLAS thread count, all matching the driver's;
   - a clean two-file run: exit 0 and a total equal to the two files' sum.
   Then a mutant sweep on the driver, one patch per mutant, each applied alone to a scratch copy, the script run, and the copy restored. The mutants: drop the `exit(1)`; skip replacing a dead worker; sum only the passes; drop the name check; drop `--warn-overwrite` forwarding; drop `enable_threaded_blas`; plus any other branch of the driver you judge worth pinning. Report which check turns red for each, and name any survivor with its reason. Keep the mutant patches and a summary log in `parallel_runner_probes/mutants/`.
4. **Rerun the gate once** at the defaults, under the gate's flags, after checking `ps` for other julia processes. Report the total, the wall time, and the load you saw.
5. Refresh `parallel_runner_probes/parallel_runner.patch` from the final `git diff`.

Report in at most 8k characters: what changed, the gate figure, the checks' results, the mutant table, and any survivor. Same working rules as before: no commits, real tree untouched, `/bin/ls` or `fd` never `ls`, long runs with `run_in_background` and no polling loops.
