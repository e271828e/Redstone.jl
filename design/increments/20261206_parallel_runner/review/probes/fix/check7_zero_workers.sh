# 7. proposed by the cold review, for driver_checks.sh: a zero override still starts one worker (pins the floor; M20 survives checks 1-6)
restore
st=$(cd "$S" && JULIA_LOAD_PATH="@" REDSTONE_TEST_WORKERS=0 perl -e 'alarm shift; exec @ARGV' $TMO julia $FLAGS test/runtests.jl declare > "$LOGS/zero.log" 2>&1; echo $?)
ok=0; [[ $st == 0 ]] && grep -q '^Running 1 files on 1 workers' "$LOGS/zero.log" && grep -qE '^Redstone: [1-9]' "$LOGS/zero.log" && ok=1
verdict "zero: REDSTONE_TEST_WORKERS=0 starts one worker and runs the file" $ok "status $st"
