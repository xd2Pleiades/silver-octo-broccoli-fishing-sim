---
name: reflect
description: End-of-session review. Lists what went wrong or took too long and proposes the smallest edit to a skill or CLAUDE.md that would have prevented it. Use at the end of every session or when the user asks to reflect.
---

# Reflect

1. Look back over this session for failed checks, work sent back to a worker, repeated
   attempts, slow commands, wrong assumptions and corrections from the user.
2. List each one with its evidence: the command, error, file or message, and what it cost.
3. For each one worth preventing, propose the smallest edit to a skill or `CLAUDE.md` that
   would have prevented it. Show the file and the exact text before and after.
   - Prefer changing or removing a line over adding one.
   - A one-off fact goes in `docs/known-issues.md`, not in a rule.
   - If no edit would have helped, say so.
4. Stop and wait for the user's OK. Do not apply any edit before then.
5. Apply only the approved edits, then show what changed.

If nothing went wrong, say that and propose nothing.
