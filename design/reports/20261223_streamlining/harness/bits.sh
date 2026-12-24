#!/bin/bash
# bits.sh: the digests of the three sets at 4d330e95 and at the tip, then their comparison
T=/private/tmp/claude-501/s/424946828606/scratchpad/track_integrate; cd $T
for set in ${1:-events bench aircraft}; do p=test; [ $set = events ] || p=examples
  for t in ${TREES:-base x8}; do julia -t 2 --startup-file=no --project=$T/trees/$t/$p $T/bitcmp.jl $T/trees/$t $T/bits_${set}_$t.txt $set > $T/bits_${set}_$t.log 2>&1 || { echo "FAILED $set $t"; tail -15 $T/bits_${set}_$t.log | cut -c1-300; }; done
  python3 $T/bitdiff.py bits_${set}_base.txt bits_${set}_${TIP:-x8}.txt
done
