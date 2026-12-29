module F
function _factorize!(system::Matrix{Float64}, pivots::Vector{Int})
    n = size(system, 1)
    @inbounds for j in 1:n
        pivot, largest = j, abs(system[j, j])
        for i in j+1:n
            size_i = abs(system[i, j])
            size_i > largest && ((pivot, largest) = (i, size_i))
        end
        pivots[j] = pivot
        # zero, subnormal, infinite and `NaN` pivots alike
        reciprocal = inv(system[pivot, j])
        isfinite(reciprocal) && isfinite(largest) || return j
        if pivot != j
            for col in 1:n
                system[j, col], system[pivot, col] = system[pivot, col], system[j, col]
            end
        end
        @simd for i in j+1:n
            system[i, j] *= reciprocal
        end
        for col in j+1:n
            factor = system[j, col]
            @simd for i in j+1:n
                system[i, col] = muladd(-factor, system[i, j], system[i, col])
            end
        end
    end
    0
end
function _solve!(rhs::Vector, system::Matrix{Float64}, pivots::Vector{Int})
    n = length(rhs)
    @inbounds for j in 1:n
        rhs[j], rhs[pivots[j]] = rhs[pivots[j]], rhs[j]
    end
    @inbounds for j in 1:n
        solved = rhs[j]
        @simd for i in j+1:n
            rhs[i] -= system[i, j] * solved
        end
    end
    @inbounds for j in n:-1:1
        solved = (rhs[j] /= system[j, j])
        @simd for i in 1:j-1
            rhs[i] -= system[i, j] * solved
        end
    end
    nothing
end
end
module H
function _factorize!(system::Matrix{Float64}, pivots::Vector{Int})
    n = size(system, 1)
    @inbounds for j in 1:n
        pivot, largest = j, abs(system[j, j])
        for i in j+1:n
            size_i = abs(system[i, j])
            size_i > largest && ((pivot, largest) = (i, size_i))
        end
        pivots[j] = pivot
        # zero, subnormal, infinite and `NaN` pivots alike
        reciprocal = inv(system[pivot, j])
        isfinite(reciprocal) && isfinite(largest) || return j
        if pivot != j
            for col in 1:n
                system[j, col], system[pivot, col] = system[pivot, col], system[j, col]
            end
        end
        @simd for i in j+1:n
            system[i, j] *= reciprocal
        end
        for col in j+1:n
            factor = system[j, col]
            iszero(factor) && continue
            @simd for i in j+1:n
                system[i, col] = muladd(-factor, system[i, j], system[i, col])
            end
        end
    end
    0
end
function _solve!(rhs::Vector, system::Matrix{Float64}, pivots::Vector{Int})
    n = length(rhs)
    @inbounds for j in 1:n
        rhs[j], rhs[pivots[j]] = rhs[pivots[j]], rhs[j]
    end
    @inbounds for j in 1:n
        solved = rhs[j]
        @simd for i in j+1:n
            rhs[i] -= system[i, j] * solved
        end
    end
    @inbounds for j in n:-1:1
        solved = (rhs[j] /= system[j, j])
        @simd for i in 1:j-1
            rhs[i] -= system[i, j] * solved
        end
    end
    nothing
end
end
