import Redstone: input_wires
import RedstoneExamples: cascade
show(stdout, MIME"text/plain"(), setdiff(input_wires(cascade(standby = true)), input_wires(cascade()))); println()
