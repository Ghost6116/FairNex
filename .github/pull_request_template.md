## What this changes

<!-- One or two sentences. Link the phase task, e.g. docs/phases/phase-1-core.md, slice 1e. -->

## Checklist

- [ ] `bash scripts/check.sh` passes locally
- [ ] Tests added or updated for the change
- [ ] Money code: money-reviewer agent run, findings fixed
- [ ] Database, Edge Function or admin code: security-reviewer agent run, findings fixed
- [ ] New or changed tables have RLS policies and pgTAP tests
- [ ] No secrets, keys or personal data in code, logs or screenshots
- [ ] Strings are in ARB files; layout checked at a phone, a tablet and a desktop width (390, 800, 1440 px)
- [ ] Docs updated if behaviour, schema or architecture changed (including `docs/diagrams/`)
- [ ] MEMORY.md updated (`/update-memory`)
