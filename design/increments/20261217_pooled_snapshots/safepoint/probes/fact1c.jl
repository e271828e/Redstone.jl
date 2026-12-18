@noinline f(x::Int) = x + 1
const stop = Threads.Atomic{Bool}(false)
function spin()
    s = 0
    while !stop[]
        s = f(s)
    end
    s
end
t = Threads.@spawn spin()
sleep(0.5)
t0 = time(); GC.gc(); println("GC.gc returned after ", round(time() - t0, digits = 3), " s")
stop[] = true; wait(t); println("done")
