const TD=Ref(1e-3); const SD=Ref(1e-3); const SPREAD=Ref(false)
@eval Redstone function _differentiate!(jacobian::FlowJacobian{T,<:Executor{D}}, model::Model{T}, control::StepController,
                         h::Float64, ordinal::Int, side::Float64) where {T,D}
    (; executor, by_state, by_time, lost) = jacobian
    (; xbuf, clock) = model.executor
    n_x = length(xbuf)
    for before in 0:SERVICE_WIDTH:n_x
        for i in eachindex(xbuf)
            scale = control.abstol + control.reltol * abs(_seconds(xbuf[i]))
            w = $SPREAD[] ? (1 + i/n_x)/2 : 1.0
            executor.xbuf[i] = _seed_slot(D, xbuf[i] + side * $SD[] * w * scale, i - before)
        end
        executor.clock.t = _seed_slot(D, clock.t + abs(side) * $TD[] * h, n_x + 1 - before)
        evaluate!(executor)
        for slot in 1:min(SERVICE_WIDTH, n_x + 1 - before)
            column = before + slot
            for i in eachindex(xbuf)
                lost[i] >= ordinal - 1 || continue
                partial = ForwardDiff.partials(executor.ẋbuf[i], slot)
                isfinite(partial) || (lost[i] = ordinal)
                partial = _finite_part(partial)
                column > n_x ? (by_time[i] = partial) : (by_state[i, column] = partial)
            end
        end
    end
    nothing
end
