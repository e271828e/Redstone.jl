cd "$(dirname "$0")"
J="julia --startup-file=no --project=env -t 6"
$J survey.jl results_S.csv . '_S$'
CORE='^(BS3|DP5|Tsit5|Rosenbrock23|Rodas3|Rodas3P|Rodas23W|ROS3PRL2|ROS34PW2_J1|ROS34PRw_J1|Rodas4|Rodas4P|Rodas5P|TRBDF2|TRBDF2_S|Kvaerno3_S|KenCarp3|KenCarp3_S|KenCarp4|KenCarp4_S|Kvaerno4_S|Kvaerno5|Kvaerno5_S|ESDIRK54I8L2SA_S|RadauIIA5|QNDF|FBDF)$'
$J survey.jl results_extra.csv '^H' "$CORE" 1e-2,1e-5,1e-7
$J survey.jl results_tail.csv '^(H4|H5|VDP|ROBER|HIRES)' '^(ROS2|ImplicitEuler)$' 1e-3
