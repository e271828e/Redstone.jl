
log=off device=none busy=0.5

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 99248/99248/99248 | 307/309/310 | 0/0/0 | 0.27/0.28/0.29 | 38/40/40 | 16/16/17 | 38/44/350 | 0/0/1 | 0/0/1 | 0/0/0 |
| wt | 3 | 0/0/0 | 0/0/0 | 0/0/0 | 0.00/0.00/0.00 | 46/46/46 | 16/20/20 | 40/47/63 | 0/0/0 | 0/0/0 | 0/0/0 |

log=off device=gui+churn busy=0.8

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 133292/133298/133298 | 384/390/393 | 0/0/0 | 0.27/0.34/0.37 | 40/42/42 | 88/90/92 | 124/210/251 | 0/1/1 | 94/116/118 | 0/0/0 |
| wt | 3 | 33344/33506/33506 | 92/93/94 | 0/0/0 | 0.33/0.33/0.36 | 28/40/42 | 101/103/107 | 300/304/324 | 1/1/1 | 1/1/1 | 0/0/0 |

log=on device=gui busy=0.5

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 100164/100165/100166 | 302/303/307 | 0/0/0 | 0.28/0.31/0.36 | 38/40/42 | 15/16/18 | 36/38/40 | 0/0/0 | 0/0/0 | 0/0/0 |
| wt | 3 | 644/644/646 | 0/0/0 | 0/0/0 | 0.00/0.00/0.00 | 59/59/59 | 16/16/17 | 27/40/44 | 0/0/0 | 0/0/0 | 0/0/0 |

log=small device=gui busy=0.8

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 100164/100166/100167 | 303/304/310 | 0/0/0 | 0.29/0.29/0.32 | 33/39/40 | 39/43/46 | 149/161/177 | 0/0/0 | 126/142/143 | 0/0/0 |
| wt | 3 | 625/644/644 | 0/0/0 | 0/0/0 | 0.00/0.00/0.00 | 58/59/59 | 16/25/25 | 33/52/62 | 0/0/0 | 0/0/0 | 0/0/0 |

log=small device=gui+churn busy=0.8

| tree | n | B a frame | collections | full | longest pause, ms | live heap, MB | lateness p99.9, µs | worst lateness, µs | frames over 200 µs | overruns | re-anchors |
|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 3 | 131606/133140/133298 | 382/387/387 | 0/0/0 | 0.28/0.30/0.41 | 39/42/43 | 98/98/101 | 242/263/280 | 1/1/2 | 153/156/157 | 0/0/0 |
| wt | 3 | 33344/33506/33506 | 92/92/94 | 0/0/0 | 0.37/0.42/0.43 | 29/33/41 | 116/124/127 | 335/391/405 | 3/3/5 | 3/5/5 | 0/0/0 |
