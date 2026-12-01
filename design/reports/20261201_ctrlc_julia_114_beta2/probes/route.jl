# Which constant-analysis route inference takes for `getproperty(s, :a)` in `f`,
# and what each route returns. A custom interpreter with its own cache wraps the
# compiler's entry points and logs every call whose argtypes hold a PartialStruct.
#   julia +1.14.0-beta2 --startup-file=no [--check-bounds=no] route.jl [force]
# force: "" (no override), "none" (deny semi-concrete eval), "semi" (grant it
# where the stock rule would say :none). The override touches only the call to
# the NamedTuple constructor, `NamedTuple{names()}(::Tuple)`.
const C = Base.Compiler
const FORCE = isempty(ARGS) ? "" : ARGS[1]

@noinline names() = Base.inferencebarrier((:a, :b))::Tuple{Symbol,Symbol}
function f()
    s = NamedTuple{names()}((rand(), 1.0))
    s.a
end

struct Owner end
const IC = isdefined(C, :InferenceCache) ? C.InferenceCache : Vector{C.InferenceResult}
struct MyInterp <: C.AbstractInterpreter
    world::UInt
    inf_params::C.InferenceParams
    opt_params::C.OptimizationParams
    inf_cache::IC
end
MyInterp() = MyInterp(Base.get_world_counter(), C.InferenceParams(), C.OptimizationParams(), IC())
C.InferenceParams(i::MyInterp) = i.inf_params
C.OptimizationParams(i::MyInterp) = i.opt_params
C.get_inference_world(i::MyInterp) = i.world
C.get_inference_cache(i::MyInterp) = i.inf_cache
C.cache_owner(::MyInterp) = Owner

haspartial(argtypes) = any(a -> a isa C.PartialStruct, argtypes)
show_args(argtypes) = join(map(string, argtypes), ", ")

function C.concrete_eval_eligible(interp::MyInterp, @nospecialize(f), result::C.MethodCallResult,
                                  arginfo::C.ArgInfo, sv::C.AbsIntState)
    r = invoke(C.concrete_eval_eligible,
               Tuple{C.AbstractInterpreter, Any, C.MethodCallResult, C.ArgInfo, C.AbsIntState},
               interp, f, result, arginfo, sv)
    if haspartial(arginfo.argtypes)
        r0 = r
        isctor = !(arginfo.argtypes[1] isa C.Const) && C.widenconst(arginfo.argtypes[1]) <: Type{<:NamedTuple}
        if !isctor
        elseif FORCE == "none" && r === :semi_concrete_eval
            r = :none
        elseif FORCE == "semi" && r === :none
            r = :semi_concrete_eval
        end
        println("  eligible: ", r0, (r === r0 ? "" : " -> forced $r"),
                "  rt=", result.rt, "  effects=", result.effects,
                "\n    args: ", show_args(arginfo.argtypes))
    end
    return r
end

function C.semi_concrete_eval_call(interp::MyInterp, mi::Core.MethodInstance, result::C.MethodCallResult,
                                   arginfo::C.ArgInfo, sv::C.AbsIntState)
    r = invoke(C.semi_concrete_eval_call,
               Tuple{C.AbstractInterpreter, Core.MethodInstance, C.MethodCallResult, C.ArgInfo, C.AbsIntState},
               interp, mi, result, arginfo, sv)
    haspartial(arginfo.argtypes) &&
        println("  semi_concrete_eval_call(", mi.def.name, ") -> ", r === nothing ? "nothing" : r.rt)
    if r !== nothing && !(arginfo.argtypes[1] isa C.Const) && C.widenconst(arginfo.argtypes[1]) <: Type{<:NamedTuple}
        ir = r.const_result.ir
        for i in 1:length(ir.stmts)
            println("      irinterp %", i, " = ", ir.stmts[i][:stmt], "  ::", ir.stmts[i][:type])
        end
    end
    return r
end

function C.const_prop_call(interp::MyInterp, mi::Core.MethodInstance, result::C.MethodCallResult,
                           arginfo::C.ArgInfo, sv::C.AbsIntState,
                           concrete_eval_result::Union{Nothing,C.ConstCallResult}=nothing)
    r = invoke(C.const_prop_call,
               Tuple{C.AbstractInterpreter, Core.MethodInstance, C.MethodCallResult, C.ArgInfo, C.AbsIntState,
                     Union{Nothing,C.ConstCallResult}},
               interp, mi, result, arginfo, sv, concrete_eval_result)
    haspartial(arginfo.argtypes) &&
        println("  const_prop_call(", mi.def.name, ") -> ", r === nothing ? "nothing" : r.rt)
    return r
end

freenames(@nospecialize rt) = (t = C.widenconst(rt); t isa UnionAll && t <: NamedTuple)
for name in (:abstract_eval_new, :abstract_eval_splatnew)
    @eval function C.$name(interp::MyInterp, e::Expr, sstate::C.StatementState, sv::C.AbsIntState)
        r = invoke(C.$name, Tuple{C.AbstractInterpreter, Expr, C.StatementState, C.AbsIntState},
                   interp, e, sstate, sv)
        freenames(r.rt) && println("      ", $(string(name)), " in ",
            sv isa C.InferenceState ? "InferenceState" : "IRInterpretationState", " -> ", r.rt)
        return r
    end
end

println("VERSION ", VERSION, "  check_bounds option ", Base.JLOptions().check_bounds,
        "  inbounds_option ", C.inbounds_option(), "  force=", repr(FORCE))
println("native return type of f: ", only(Base.return_types(f, ())))
println("custom interpreter, inference trace:")
rt = only(Base.code_typed(f, (); interp = MyInterp(), optimize = false))[2]
println("custom interpreter return type of f: ", rt)
