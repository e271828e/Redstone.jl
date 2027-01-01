#!/bin/sh
# make_ex_param.sh <folder>, from the repository's root: copies examples/ to <folder>/ex_param,
# its pitch-rate and attitude gains read from `Main.G`, a Ref of (Kp, Ki, Kp, Ki), and its tests
# run against the copy. probe8.jl and probe9.jl need it beside them. For the whole testset:
#   const G = Ref((0.4, 1.2, 2.0, 0.5))
#   include("ex_param/src/RedstoneExamples.jl"); include("ex_param/test/runtests.jl")
# under --project=docs. It holds while cascade() has the gains of 2027-01-01.
set -e
cp -R examples "$1/ex_param"
sed -i '' -e 's/θ_ctl = pid(Kp = 2.0, Ki = 0.5/θ_ctl = pid(Kp = Main.G[][3], Ki = Main.G[][4]/' \
          -e 's/q_ctl = pid(Kp = 0.2, Ki = 0.4/q_ctl = pid(Kp = Main.G[][1], Ki = Main.G[][2]/' "$1/ex_param/src/longitudinal.jl"
sed -i '' -e 's/^using Redstone, RedstoneExamples/using Redstone, .RedstoneExamples/' \
          -e 's/^import RedstoneExamples/import .RedstoneExamples/' "$1"/ex_param/test/*.jl
