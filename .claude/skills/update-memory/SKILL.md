---
name: update-memory
description: Update MEMORY.md with this session's progress, decisions, gotchas and next step. Use at the end of every work session.
disable-model-invocation: true
---

Update `MEMORY.md` for this session.

1. Status: set the current phase, today's date as "Last session", the next concrete step, and any
   blocker.
2. Decisions: add each decision made this session, newest first, with the date and one line of
   why. For big decisions (stack, data model, security), also write a record in `docs/decisions/`.
3. Done and In progress: move finished work to Done; list unfinished work with the file and what
   is left.
4. Known issues and gotchas: add anything that surprised us, so the next session avoids it.
5. Open questions: add questions only the owner can answer; tick the answered ones.
6. Keep MEMORY.md under about 120 lines: move the oldest Done and Decisions entries to
   `docs/memory-archive.md`.
7. Show the MEMORY.md diff and suggest a conventional commit message for the session's work.
