# Sums, per generator, what `--trace-compile` lists between the MARK lines of signatures 2 to 6.
/^MARK/ { g=$2; k=$3; next }
/precompile\(/ && g != "none" && k>1 { n[g]++; t[g]+=$2; if (k==6) print "   " g " | " substr($0,1,230) > "/dev/stderr" }
END { for (g in n) printf "%-44s methods/sig %.1f  ms/sig %.2f\n", g, n[g]/5, t[g]/5 }
