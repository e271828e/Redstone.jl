"""timing.py <old> <new>: `timing.jl` on two revisions, by the bench's own rounds, turns and marks."""
import pathlib, sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[2] / "tools" / "bench"))
import compare

compare.PARTS = {"adaptive": ([(str(HERE / "timing.jl"), "25")], 8, "1")}
compare.SMOKE = {"adaptive": ([(str(HERE / "timing.jl"), "2")], 1, "1")}
compare.main()
