
device=gui+churn busy=0.5 frames=20000

| tree | n | B a frame | collections | longest pause, µs | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | collections under way at a scheduled start, sum | late, a pause over its start, sum | late, a pause in the period before, sum | late after a late frame, sum | late, other, sum | collections by tenth of the period, sum |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 133298/133298/133301 | 375/377/381 | 336/345/409 | 14/15/16 | 40/41/46 | 0/0/0 | 0/0/0 | 0 | 0 | 0 | 0 | 0 | 0 0 0 808 325 0 0 0 0 0 |
| wt | 3 | 33396/33502/33503 | 86/87/87 | 550/565/1411 | 17/19/20 | 156/164/997 | 0/0/2 | 0/0/1 | 3 | 1 | 0 | 1 | 0 | 0 0 0 0 260 0 0 0 0 0 |

device=gui+churn busy=0.65 frames=20000

| tree | n | B a frame | collections | longest pause, µs | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | collections under way at a scheduled start, sum | late, a pause over its start, sum | late, a pause in the period before, sum | late after a late frame, sum | late, other, sum | collections by tenth of the period, sum |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 130358/133298/133298 | 370/378/378 | 352/466/506 | 23/25/30 | 62/262/283 | 0/1/1 | 0/1/2 | 2 | 2 | 0 | 0 | 0 | 0 0 0 0 740 380 5 0 0 1 |
| wt | 3 | 33365/33506/33506 | 85/88/89 | 488/515/594 | 18/22/28 | 248/276/327 | 1/1/1 | 0/0/0 | 4 | 3 | 0 | 0 | 0 | 0 0 0 0 0 259 3 0 0 0 |

device=gui+churn busy=0.8 frames=20000

| tree | n | B a frame | collections | longest pause, µs | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | collections under way at a scheduled start, sum | late, a pause over its start, sum | late, a pause in the period before, sum | late after a late frame, sum | late, other, sum | collections by tenth of the period, sum |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 133268/133298/133298 | 376/377/378 | 342/350/386 | 101/115/119 | 185/353/1010 | 0/1/8 | 148/156/161 | 3 | 4 | 1 | 3 | 1 | 0 0 1 0 0 0 1117 13 0 0 |
| wt | 3 | 33502/33506/33506 | 85/86/89 | 498/627/656 | 131/132/166 | 418/552/685 | 5/6/12 | 4/5/11 | 9 | 9 | 2 | 10 | 2 | 0 0 0 0 0 0 242 18 0 0 |

device=tail busy=0.5 frames=20000

| tree | n | B a frame | collections | longest pause, µs | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | collections under way at a scheduled start, sum | late, a pause over its start, sum | late, a pause in the period before, sum | late after a late frame, sum | late, other, sum | collections by tenth of the period, sum |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| wt | 3 | 0/0/0 | 0/0/0 | none | 9/15/97 | 34/40/3567 | 0/0/11 | 0/0/3 | 0 | 0 | 0 | 8 | 3 | 0 0 0 0 0 0 0 0 0 0 |

device=hil busy=0.5 frames=20000

| tree | n | B a frame | collections | longest pause, µs | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | collections under way at a scheduled start, sum | late, a pause over its start, sum | late, a pause in the period before, sum | late after a late frame, sum | late, other, sum | collections by tenth of the period, sum |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| wt | 3 | 2114/2114/2114 | 0/0/0 | none | 16/16/17 | 48/49/56 | 0/0/0 | 0/0/0 | 0 | 0 | 0 | 0 | 0 | 0 0 0 0 0 0 0 0 0 0 |

device=hil busy=0.8 frames=60000

| tree | n | B a frame | collections | longest pause, µs | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | collections under way at a scheduled start, sum | late, a pause over its start, sum | late, a pause in the period before, sum | late after a late frame, sum | late, other, sum | collections by tenth of the period, sum |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| wt | 3 | 2137/2137/2137 | 4/4/5 | 4818/6182/6830 | 44/47/2047 | 4738/6123/6759 | 41/45/115 | 5/5/6 | 13 | 41 | 0 | 157 | 3 | 0 0 0 0 0 0 7 4 2 0 |
