# Benchmark results (stage 10)

Our measuring stick: run a bot-only batch before and after every change and compare the summary.

How to run: in `ReplicatedStorage/Shared/Config` set `Participants.BotOnly = true` (rounds count: `Benchmark.Rounds`, default 20),
press Play (Test or Run), wait. Output shows one line per round and, after the last round, the summary table
(also kept in `ServerStorage/BenchmarkReport` while the session runs). Copy the summary here with the date, the git tag and what changed.
Set `BotOnly` back to `false` afterwards.

A full batch takes at most about 20 x (3 + 15 + 240 + 2) s = 87 minutes; rounds where seekers catch everyone end sooner.

## 2026-11-08, stage 10 machinery check (NOT a baseline: 3 rounds, seek shortened to 60 s by the test harness)

```
===== Benchmark: 3 bot-only rounds | difficulty Normal | 8 participants | hide 15 s, seek 60 s =====
  #  winner   first catch  last catch  caught  survived  mistakes  taunts
  1  Hiders           4 s         4 s     1/7         6         1      12
  2  Hiders          22 s        54 s     2/7         5         0      11
  3  Hiders          45 s        45 s     1/7         6         0      12
Seeker win rate:            0% (0 of 3)
Time to first catch:        avg 24 s (rounds with a catch: 3 of 3)
Time to last catch:         avg 34 s
Mistaken shots per round:   0.3
Taunts per round:           11.7
Hiders survived per round:  5.7 of 7.0 (81%)
```
