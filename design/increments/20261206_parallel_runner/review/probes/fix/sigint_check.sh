# 8. proposed by the cold review: SIGINT at the driver mid-file leaves no worker. Red on fcc6aa37 (the busy worker
# lives on, PPID 1, until its file ends), green with fix/sigint_fix.patch. Probe form: edge.sh sigint, FIX=1 edge.sh sigint.
restore
(cd "$S" && JULIA_LOAD_PATH="@" exec julia $FLAGS test/runtests.jl library declare) > "$LOGS/sigint.log" 2>&1 &
D=$!; sleep 90; kill -INT $D; wait $D; st=$?; sleep 5
alive=$(pgrep -f -- "--bind-to 127.0.0.1 --worker" | tr '\n' ' ')
ok=0; [[ $st == 130 && -z $alive ]] && ok=1
verdict "sigint: Ctrl-C at the driver mid-file leaves no worker 5 s after its exit" $ok "status $st; alive [$alive]"
[[ -n $alive ]] && kill -9 $alive
