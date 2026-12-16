const VEH = joinpath(@__DIR__, "veh.dll")
println("handler installed: ", ccall((:install, VEH), Cint, (Ptr{Cvoid},), cglobal((:__julia_personality, "libjulia-internal"))))
atexit(() -> println("safepoint faults claimed: ", ccall((:count, VEH), Clong, ())))
