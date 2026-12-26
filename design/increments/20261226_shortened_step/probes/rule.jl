# The scaled rule for an accepted step the `Model` shortened, switched on in the session.
# `LIMIT` is the ratio past which the controller stays as it is, and 1 gives today's rule.
import Redstone
const LIMIT = Ref(10.0)
const ATTEMPTS = Ref(0); const REJECTED = Ref(0); const SHORTENED = Ref(0); const LEFT = Ref(0)
@eval Redstone function _decide!(stepper::RKStepper{BS3}, h::Float64, scaled_error::Float64)
    control = stepper.control
    $ATTEMPTS[] += 1
    starting = control.proposal == Inf
    if !isfinite(scaled_error) || scaled_error > 1
        $REJECTED[] += 1
        shrink = isfinite(scaled_error) ? max(STEP_STRONGEST, STEP_SAFETY / cbrt(scaled_error)) : STEP_STRONGEST
        control.proposal = h * shrink
        starting && (control.proposal = min(control.proposal, _starting_bound(stepper)))
        return false
    end
    ratio = control.proposal / h
    if $LIMIT[] > 1 && isfinite(ratio) && ratio > 1
        $SHORTENED[] += 1
        ratio > $LIMIT[] && ($LEFT[] += 1; return true)
        scaled_error *= ratio^3
        h = control.proposal
    end
    factor = control.memory == 0.0 ? STEP_SAFETY / cbrt(scaled_error) :
             STEP_SAFETY * scaled_error^-STEP_PI_ERROR * control.memory^STEP_PI_MEMORY
    control.proposal = h * clamp(factor, STEP_SHRINK, STEP_GROWTH)
    control.memory = max(scaled_error, STEP_MEMORY_FLOOR)
    true
end
