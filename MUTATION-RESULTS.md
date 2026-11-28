# Mutation results

Every number below was produced by `tests/mutate.sh` on this machine (macOS 27.2, arm64) on
2026-11-28. The campaign's rule: a mutation that does not change the file is reported as such,
because a no-op mutant looks exactly like a survivor.

| mutation | file | suite |
|---|---|---|
| both symlink guards removed | `flatten-install.sh` | **caught** — 3 failures |
| symlink guard only | `flatten-install.sh` | survived (equivalent mutant) |
| `rm` before copy only | `flatten-install.sh` | survived (equivalent mutant) |
| post-copy verification removed | `flatten-install.sh` | survived — **gap** |
| hash mismatch exits 0 | `run-homm5.sh` | **caught** |
| hash comparison inverted | `run-homm5.sh` | **caught** — 4 failures |
| `chmod +x` on the launcher removed | `make-app.sh` | **caught** |
| fps sample regex broken | `measure-homm5-fps.sh` | **caught** — 3 failures |

## The one that matters

Removing both symlink guards reproduces the defect the guide originally had, and the suite names it:

```
FAIL  T1 install exe untouched      expected [PACKED-ORIGINAL] got [UNPACKED]
FAIL  T1 flat exe is a regular file  symlink
FAIL  T1 flatten exits 0             expected [0] got [3]
```

Verified independently that the hazard is real: on macOS, `cp src dst` where `dst` is a symlink
writes **through** it, leaving the link in place and the target modified.

## Equivalent mutants, and why they are kept

Neither guard alone is load-bearing: the loop skips `H5_Game.exe`, and a `rm -f` before the copy
would also remove a stray link. Removing one leaves the other doing the work, so the suite correctly
sees no behavioural change. Both stay in the script as defence in depth — the cost of being wrong
once is a replaced file in the user's game install.

## Known gap

The post-copy verification (regular file, matching SHA-256) has no test, because provoking a silent
copy failure needs a fault that fixtures cannot easily create. It is cheap insurance rather than
logic; a future test could mount a read-only `FLAT` and assert the exit code.
