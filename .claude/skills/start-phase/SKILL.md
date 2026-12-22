---
name: start-phase
description: Start or continue a roadmap phase. Reads MEMORY.md and the phase file, checks the previous gate, proposes a plan, then builds in small checked slices.
argument-hint: "[phase-number]"
disable-model-invocation: true
---

Start or continue phase $ARGUMENTS of the roadmap.

1. Read `MEMORY.md`, `docs/ROADMAP.md` and the file in `docs/phases/` whose name starts with
   `phase-$ARGUMENTS-`. Read every doc that phase file lists under "Read first".
2. Check the gate of the previous phase in `docs/ROADMAP.md`. If it is not met, stop and tell me
   exactly what is missing.
3. Summarise in 3 to 5 lines what is already done for this phase, from MEMORY.md and the code.
4. Write a plan: the slices in order, the files each slice touches, the tests each slice adds,
   and any decision only I can make. If we are not in Plan mode, wait for my "go" before editing.
5. Build one slice at a time. After each slice run `bash scripts/check.sh`, fix every failure,
   then summarise the slice in a few lines and tick its box in the phase file.
6. After money code changes, use the money-reviewer agent. After SQL, RLS, Edge Function or admin
   changes, use the security-reviewer agent. Fix what they report before the next slice.
7. When every task in the phase file is ticked, test the phase gate and report pass or fail with
   the evidence (commands run, results).
8. Finish the session with /update-memory.
