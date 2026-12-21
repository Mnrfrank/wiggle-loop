---
name: duet
description: Claude and Gemini work on a task together like one brain — both read the brief, each does the part it is best at, and Claude merges the result. Use for every Wiggle Loop task once the Gemini key is saved (tools/duet/gemini.py works), and whenever the owner says "duet".
---

# Duet — Claude + Gemini on one task

Two models, one result. **Claude leads**: it is the only one with the repo,
the tools, the tests and git. **Gemini** reads what Claude sends it and gives
its expert part back as text. Nothing Gemini says lands unchecked.

Client: `python3 tools/duet/gemini.py` (`models`, `ask --role R --file F --image I [--stdin] "task"`).
Check first: `python3 tools/duet/gemini.py models` — if it fails, say so once
and carry on solo.

## Who does what

| Part | Claude | Gemini |
|---|---|---|
| Read the task + CLAUDE.md | yes | yes (the rules travel with every brief) |
| Plan | drafts it | `--role plan`: second plan, risks, disagreements |
| Visual design, art, motion, game feel | builds it | `--role design` on real screenshots (`WIGGLE_SHOT=1`, play-test shots) |
| Big read-throughs (many files at once) | picks the files | `--role audit` |
| Code | writes, runs, tests | `--role patch` only for a second take, applied by Claude after checking |
| Review before the gate | self-review | `--role review` on `git diff` |
| Tests, gate, merge, APK | always Claude | never |

## Flow for each task

1. **Brief both.** Claude reads the task and the code, then sends Gemini the
   same brief with the files that matter (`--role plan`). Short, real files,
   not the whole repo.
2. **Merge the plans.** Where they agree, go. Where they differ, decide by
   evidence (the code, a test, a screenshot), not by who said it. Tell the
   owner about a real disagreement in one line.
3. **Split the work by expertise** (table above) and do it — e.g. Claude
   writes the code while Gemini critiques the screenshots of the first build.
4. **Cross-check.** Gemini reviews the diff (`git diff origin/main | ... --role review --stdin`)
   and, for anything visual, the new screenshots (`--role design`). Claude
   checks every finding in the code; real ones get fixed, wrong ones are
   dropped with a reason.
5. **Gate as usual** (`tools/local-release.sh`), merge, send the APK.
6. **Report as one voice**, with a line on what Gemini contributed
   (e.g. "Gemini caught X", "Gemini's layout idea used for Y").

## Rules

- Never send secrets, `.env`, keystores, `google-services.json` or the
  owner's personal details to Gemini. Source code, CLAUDE.md and screenshots
  are fine.
- Gemini's patches and claims are untrusted until checked against the code
  and tests — the same as any outside audit (E-9, N-1).
- Keep calls few and purposeful: one plan, one design pass per visual
  change, one review per diff.
