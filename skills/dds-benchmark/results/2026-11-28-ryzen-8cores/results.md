| case | RMW | QoS | runs | connected | discovery all (ms) | latency p50 (µs) | p99 worst topic (µs) | loss % | CPU (cores) | memory (MB) |
|---|---|---|---|---|---|---|---|---|---|---|
| small (10 nodes) | cyclone | reliable | 2 | 40/40 | 161 | 36 | 809 | 0.00 | 0.14 | 154 |
| small (10 nodes) | cyclone-local | reliable | 2 | 40/40 | 49 | 31 | 121 | 0.00 | 0.09 | 156 |
| small (10 nodes) | fastdds | reliable | 2 | 40/40 | 354 | 34 | 112 | 0.00 | 0.13 | 280 |
| small (10 nodes) | fastdds-local | reliable | 2 | 40/40 | 280 | 34 | 118 | 0.00 | 0.12 | 276 |
| medium (30 nodes) | cyclone | reliable | 2 | 360/360 | 378 | 53 | 979 | 0.00 | 1.54 | 558 |
| medium (30 nodes) | cyclone-local | reliable | 2 | 360/360 | 288 | 29 | 813 | 0.00 | 0.69 | 562 |
| medium (30 nodes) | fastdds | reliable | 2 | 360/360 | 1456 | 44 | 418 | 0.00 | 1.22 | 1070 |
| medium (30 nodes) | fastdds-local | reliable | 2 | 360/360 | 1322 | 45 | 354 | 0.00 | 1.22 | 1064 |
| large (60 nodes) | cyclone | reliable | 2 | 375/900 | 424 | 55 | 1017 | 0.00 | 1.80 | 620 |
| large (60 nodes) | cyclone-local | reliable | 2 | 900/900 | 1354 | 34 | 2349 | 0.00 | 2.08 | 1362 |
| large (60 nodes) | fastdds | reliable | 2 | 900/900 | 2914 | 72 | 84960 | 0.00 | 4.30 | 2852 |
| large (60 nodes) | fastdds-local | reliable | 2 | 605/900 | 2349 | 56 | 1996 | 0.00 | 3.08 | 2550 |
| xlarge (100 nodes) | cyclone | reliable | 2 | 355/1500 | 460 | 54 | 1065 | 0.00 | 1.71 | 618 |
| xlarge (100 nodes) | cyclone-local | reliable | 2 | 1500/1500 | 8371 | 50 | 82146 | 0.00 | 5.11 | 2810 |
| xlarge (100 nodes) | fastdds | reliable | 2 | 1034/1500 | 22970 | 16489 | 385336 | 0.31 | 9.31 | 6136 |
| xlarge (100 nodes) | fastdds-local | reliable | 2 | 590/1500 | 12346 | 99 | 318484 | 0.08 | 6.64 | 4486 |
| bigmsg (4 nodes) | cyclone | reliable | 2 | 6/6 | 120 | 1180 | 3141 | 0.00 | 0.06 | 76 |
| bigmsg (4 nodes) | cyclone-local | reliable | 2 | 6/6 | 120 | 810 | 2214 | 0.00 | 0.05 | 76 |
| bigmsg (4 nodes) | fastdds | reliable | 2 | 6/6 | 236 | 302 | 10766 | 0.00 | 0.03 | 112 |
| bigmsg (4 nodes) | fastdds-local | reliable | 2 | 6/6 | 336 | 300 | 10677 | 0.00 | 0.03 | 112 |
