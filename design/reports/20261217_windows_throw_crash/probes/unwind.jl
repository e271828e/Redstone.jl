# Where does each frame's return address sit in the range Windows has for its function?
struct Boom <: Exception end
const SINK = Ref{Any}()
@noinline nested_inside(n) = n == 0 ? (ccall(:jl_throw, Cvoid, (Any,), Boom()); 0) :
    try nested_inside(n - 1) catch; ccall(:jl_throw, Cvoid, (Any,), Boom()); SINK[] = n; n end
@noinline tail() = throw(Boom())                                   # the throw ends the function
@noinline mid(x) = (x > 0 && throw(Boom()); SINK[] = x; x + 1)     # code beside the throw
@noinline deep(n) = n == 0 ? throw(Boom()) : (deep(n - 1); nothing)
@noinline nested(n) = n == 0 ? throw(Boom()) : try nested(n - 1) catch; throw(Boom()) end

function entry(address)
    base = Ref{UInt64}(0)
    p = ccall((:RtlLookupFunctionEntry, "ntdll"), Ptr{UInt32}, (UInt64, Ptr{UInt64}, Ptr{Cvoid}), address, base, C_NULL)
    p == C_NULL ? nothing : (base[] + unsafe_load(p, 1), base[] + unsafe_load(p, 2))
end
hex(x) = string(x; base = 16)
println("Julia ", VERSION, ", LLVM ", Base.libllvm_version)
for (name, f) in (("tail", tail), ("mid", () -> mid(1)), ("deep", () -> deep(2)), ("nested", () -> nested(2)), ("inside", () -> nested_inside(2)))
    bt = try f() catch; catch_backtrace() end
    for ip in bt
        ip isa Ptr || continue
        frames = StackTraces.lookup(ip)
        any(fr -> fr.func in (:tail, :mid, :deep, :nested, :nested_inside), frames) || continue
        a = UInt64(ip) + 1          # the backtrace holds the byte before the return address
        at, before = entry(a), entry(a - 1)
        bytes = join((string(unsafe_load(Ptr{UInt8}(a + i)); base = 16, pad = 2) for i in -3:5), " ")
        println(rpad(name, 8), first(frames).func, ":", first(frames).line, " return address ", hex(a),
                at === nothing ? "  NO ENTRY" : at == before ? "  own entry" : "  ANOTHER FUNCTION'S ENTRY", before === nothing ? ", none before it" :
                ", function ends $(Int(before[2]) - Int(a)) bytes after", "   bytes ", bytes)
    end
end
