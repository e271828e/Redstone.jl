# count_blocks.jl: how many basic blocks LLVM's optimized code of each large test function has.
#
#   JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test design/tools/count_blocks.jl [file...]
#
# A file is named as the suite names it, `trace` for `test_trace.jl`. Without one, the tool reads them all.
# It compiles the functions and runs no test. The count depends on the Julia that runs the script.
#
# A `*` marks a function of more than `LIMIT` blocks, the size past which `design/rules/code_rules.md`
# splits it. The tool then exits with 1. It leaves out a function that takes arguments, as those of
# `test_show.jl` do, and one of fewer than `LEAST` blocks before LLVM, which is far from the limit.

using InteractiveUtils: code_llvm

const LIMIT = 5000
const LEAST = 1000

include(joinpath(dirname(dirname(@__DIR__)), "test", "RedstoneTests.jl"))

lowered_blocks(method) = length(Base.Compiler.compute_basic_blocks(Base.uncompressed_ast(method).code).blocks)

# Each block but the first opens with a label at the start of a line.
function llvm_blocks(fn)
    code = sprint(io -> code_llvm(io, fn, (); raw = true, optimize = true, debuginfo = :none))
    1 + count(line -> occursin(r"^[^ ;].*:(\s+; preds.*)?$", line), eachline(IOBuffer(code)))
end

function count_blocks(files)
    counts = Tuple{Int, Symbol}[]
    for name in Base.names(RedstoneTests; all = true)
        fn = getglobal(RedstoneTests, name)
        fn isa Function || continue
        for method in methods(fn, (), RedstoneTests)
            basename(string(method.file)) in files && !Base.hasgenerator(method) || continue
            method.nargs == 1 && lowered_blocks(method) >= LEAST || continue
            push!(counts, (llvm_blocks(fn), name))
        end
    end
    sort!(counts; rev = true)
end

# At top level, since a running function does not see the methods that it loads.
const NAMES = isempty(ARGS) ? collect(RedstoneTests.FILES) : ARGS
foreach(RedstoneTests.test_function, NAMES)
const COUNTS = count_blocks(Set("test_$name.jl" for name in NAMES))
for (blocks, name) in COUNTS
    println(blocks > LIMIT ? "* " : "  ", lpad(blocks, 6), "  ", name)
end
exit(any(>(LIMIT) ∘ first, COUNTS) ? 1 : 0)
