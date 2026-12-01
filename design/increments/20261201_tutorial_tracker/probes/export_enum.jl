module Pkg9
export FlightMode, MANUAL, CASCADE, TRACKER, takes
@enum FlightMode MANUAL CASCADE TRACKER
takes(mode) = convert(FlightMode, mode)
end

module PageDefinesFirst            # the page: its own enum, then `using`
using ..Pkg9
@enum FlightMode MANUAL CASCADE TRACKER
println("defined before use:  TRACKER isa Pkg9.FlightMode = ", TRACKER isa Pkg9.FlightMode)
try takes(TRACKER) catch e; println("  takes(TRACKER) -> ", typeof(e)) end
end

module PageUsesFirst               # the exported name used, then the page's own enum
using ..Pkg9
println("exported name in use: TRACKER isa Pkg9.FlightMode = ", TRACKER isa Pkg9.FlightMode)
try
    @eval @enum FlightMode MANUAL CASCADE TRACKER
    println("  own enum defined after use; TRACKER isa Pkg9.FlightMode = ", @eval(TRACKER isa Pkg9.FlightMode))
catch e
    println("  own enum after use -> ", sprint(showerror, e)[1:min(end, 160)])
end
end

module PageImports                 # the page imports the package's enum and defines none
import ..Pkg9: FlightMode, MANUAL, CASCADE, TRACKER, takes
println("imported, none defined: takes(TRACKER) = ", takes(TRACKER))
end
