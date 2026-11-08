# Benchmark results (stage 10)

Our measuring stick: run a bot-only batch before and after every change and compare the summary.

How to run: in `ReplicatedStorage/Shared/Config` set `Participants.BotOnly = true` (rounds count: `Benchmark.Rounds`, default 20),
press Play (Test or Run), wait. Output shows one line per round and, after the last round, the summary table
(also kept in `ServerStorage/BenchmarkReport` while the session runs). Copy the summary here with the date, the git tag and what changed.
Set `BotOnly` back to `false` afterwards.

A full batch takes at most about 20 x (3 + 15 + 240 + 2) s = 87 minutes; rounds where seekers catch everyone end sooner.

## 2026-11-08, BASELINE (tag stage10): rule-based brains as built in stage 9, difficulty Normal, real timings

Run by Claude Code in Test mode (one human client as spectator in the lobby), ~85 minutes, no errors in Output.

```
===== Benchmark: 20 bot-only rounds | difficulty Normal | 8 participants | hide 15 s, seek 240 s =====
  #  winner   first catch  last catch  caught  survived  mistakes  taunts
  1  Seekers         28 s       160 s     7/7         0         5      25
  2  Hiders          14 s       210 s     3/7         4        10      31
  3  Seekers         24 s       131 s     7/7         0         9      18
  4  Hiders          47 s       233 s     5/7         2         7      30
  5  Hiders          37 s        38 s     2/7         5         4      37
  6  Seekers         32 s       114 s     7/7         0         3      14
  7  Hiders          15 s       169 s     3/7         4        12      33
  8  Hiders          23 s       203 s     5/7         2        15      25
  9  Hiders          44 s       167 s     3/7         4         1      41
 10  Hiders          32 s        32 s     1/7         6         3      43
 11  Hiders          11 s       211 s     5/7         2        10      21
 12  Seekers         12 s       110 s     7/7         0         7      11
 13  Seekers          3 s       117 s     7/7         0         6       6
 14  Hiders          47 s        90 s     3/7         4         5      36
 15  Hiders          39 s       121 s     5/7         2        12      24
 16  Hiders          49 s       210 s     3/7         4         5      44
 17  Hiders          16 s       225 s     6/7         1         9      34
 18  Seekers         29 s       157 s     7/7         0         7      22
 19  Hiders          13 s       231 s     5/7         2        10      25
 20  Hiders          53 s       129 s     4/7         3         8      33
Seeker win rate:            30% (6 of 20)
Time to first catch:        avg 28 s (rounds with a catch: 20 of 20)
Time to last catch:         avg 153 s
Mistaken shots per round:   7.4
Taunts per round:           27.6
Hiders survived per round:  2.2 of 7.0 (32%)
```

What we read from it:
- The game is fairly balanced (seekers win 30 %, on average 4.8 of 7 hiders get caught), and every round had a catch, usually within the first half minute.
- Bot hiders taunt a lot: about 28 taunts per round (one per bot every ~60 s) — the knob is `Config.Brains.Hider.TauntChancePerSecond`. Rounds with few taunts are the ones seekers won quickly (rounds 12, 13).
- Bot seekers shoot about 7 NPC animals per round by mistake (knobs: difficulty `SuspicionThreshold`, `Brains.Seeker` suspicion rates).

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
