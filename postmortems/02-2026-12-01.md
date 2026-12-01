# Postmortem: <drill number and title>

Date: YYYY-MM-DD · Severity: P1/P2/P3 · Time to mitigate: NN min

## Summary
One or two sentences: what broke, for whom, for how long.

## Impact
Who or what was affected, and how badly.

## Timeline
- HH:MM alert / symptom noticed
- HH:MM first command run, what it showed
- HH:MM root cause identified
- HH:MM fix pushed to Git (commit sha)
- HH:MM fix verified

## Root cause
One sentence that explains all the evidence.

## How the change got through
Which check was missing, skipped or bypassed? (Pushed straight to main? No policy check? Manual change outside Git?)

## Resolution
What you changed, and **where** (which file in Git, revert or fix-forward).

## What went well / badly
- Went well:
- Went badly:
- Wrong turns (hypotheses you ruled out, and the clue that ruled them out):

## Action items
- [ ] The guard that stops it next time (CI check, alert, automation), and where it lives in the repo.

## Commands I'll remember
```
```
