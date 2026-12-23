# trial.sh <name> <project> <expression> <n>: SIGTERM a Julia that compiles all the time, count the ones that hang
S=/private/tmp/claude-501/s/424946828606/scratchpad/hang; name=$1; h=0; n=0
for i in $(seq 1 $4); do
  julia --startup-file=no --project=$2 -e "$3; include(\"$S/busy.jl\")" > $S/$name.out 2>/dev/null & p=$!
  for w in $(seq 1 100); do grep -q ready $S/$name.out && break; sleep 0.1; done
  grep -q ready $S/$name.out || { kill -9 $p 2>/dev/null; wait $p 2>/dev/null; continue; }
  sleep 0.$((RANDOM % 5 + 2)); kill -TERM $p; n=$((n+1))
  for w in $(seq 1 15); do kill -0 $p 2>/dev/null || break; sleep 0.1; done
  kill -0 $p 2>/dev/null && { h=$((h+1)); kill -9 $p; }
  wait $p 2>/dev/null; : > $S/$name.out
done
echo "$name: $h of $n still alive 1.5 s after SIGTERM"
