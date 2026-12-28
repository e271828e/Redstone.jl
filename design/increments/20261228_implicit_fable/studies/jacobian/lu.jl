"""Factor `A` in place by partial pivoting, column by column (right-looking), and return 0 or the first zero pivot."""
function plain_lu!(A::Matrix{Float64}, p::Vector{Int})
    n = size(A, 1)
    @inbounds for k in 1:n
        q, big = k, abs(A[k, k])
        for i in k+1:n
            a = abs(A[i, k]); a > big && ((q, big) = (i, a))
        end
        p[k] = q
        big > 0 || return k                 # also a NaN column's: `NaN > 0` is false
        if q != k
            for j in 1:n; A[k, j], A[q, j] = A[q, j], A[k, j]; end
        end
        d = inv(A[k, k])
        @simd for i in k+1:n; A[i, k] *= d; end
        for j in k+1:n
            f = A[k, j]
            @simd for i in k+1:n; A[i, j] = muladd(-f, A[i, k], A[i, j]); end
        end
    end
    0
end
"""Solve in place, for a right-hand side of `Float64`s or `Dual`s."""
function plain_solve!(A::Matrix{Float64}, p::Vector{Int}, b::AbstractVector)
    n = length(b)
    @inbounds for k in 1:n; q = p[k]; q == k || ((b[k], b[q]) = (b[q], b[k])); end
    @inbounds for k in 1:n
        f = b[k]
        @simd for i in k+1:n; b[i] -= A[i, k] * f; end
    end
    @inbounds for k in n:-1:1
        f = (b[k] /= A[k, k])
        @simd for i in 1:k-1; b[i] -= A[i, k] * f; end
    end
    b
end
