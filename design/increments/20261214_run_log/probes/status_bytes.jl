using Redstone
const R = Redstone
mk(n) = Vector{R.WriterStatus}(undef, n)
mk(2); 
for n in 2:4
    mk(n); a = @allocated mk(n)
    println("writers ", n, "  vector of WriterStatus ", a, " B   sizeof(WriterStatus) ", sizeof(R.WriterStatus), "  KindCounts ", sizeof(R.KindCounts))
end
