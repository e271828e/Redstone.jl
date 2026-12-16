struct Boom <: Exception end
@noinline nested(n) = n == 0 ? throw(Boom()) : try nested(n - 1) catch; throw(Boom()) end
churn(stop) = while time() < stop
    wait(Threads.@spawn try nested(20) catch end)
end
stop = time() + 60
@sync begin
    for _ in 1:3
        Threads.@spawn churn(stop)
    end
    Threads.@spawn while time() < stop
        GC.gc(false)
    end
end
println("survived ", VERSION)
