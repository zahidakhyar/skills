# Step 8: PR body

The shape, in this order, then the rule for each section. Sections marked *conditional* are written only when their condition holds; no section ever says "none" or "N/A".

```markdown
Closes #N

## Summary

<1–2 sentences: what changes for the user or the system after merge.>

- <one change per bullet: what, where ([file.ts](src/path/file.ts)), why this approach>

### Why <approach>

## Flow

**Before** <mermaid block>
**After** <mermaid block>

## Rollout

## Risk

<Low|Medium|High>: <the file or area that set the tier, one sentence.>

## Revert

- <a `git revert` of the merge commit is enough, or one extra step per bullet>

## Test plan

- [x] `<exact command>` → <result: files/tests count, exit code, measured numbers>
- [ ] UNVERIFIED: <what was not run locally>. <Why, and who runs it (CI, after deploy).>

## Screenshots

| Route | 375 | 1280 |
|---|---|---|
| `/orders` | ![/orders at 375](https://github.com/<owner>/<repo>/blob/pr-assets/<branch-slug>/orders-375-light.png?raw=true) | ![/orders at 1280](https://github.com/<owner>/<repo>/blob/pr-assets/<branch-slug>/orders-1280-light.png?raw=true) |

## Out of scope
```

- **`Closes`** — the first line, one line per issue found or created (`Closes owner/repo#N` for another repo). No opening paragraph above it.
- **Summary** — the opening sentence states the outcome, the bullets state the changes. Each bullet is one line, at most 5 bullets; longer detail moves to the issue. When `## Flow` is written, the bullets are one per changed file, shaped `[file](path): <why it changed>`; states, steps, and their order appear only in the diagram. It says what changed and why, not the problem: the problem already lives in the issue, and repeating it creates two sources that can disagree. Exception: the issue found is empty or title-only, or step 8 in `SKILL.md` could not create one → add a 2–3 line `## Problem` before Summary, and say in the output that the issue needs filling in. A PR closing several issues → one bullet per issue, prefixed `#N:`.
- **`### Why <approach>`** (conditional) — written only when the change compared two or more named options or measured something (numbers exist). No comparison or numbers → omit the section. Content is data, ideally a table (option, result, numbers), not opinion.
- **`## Flow`** (conditional) — the diff changes call order, adds/removes a state transition, or moves a dependency between modules/services. One fenced `mermaid` block under **Before**, one under **After**: `sequenceDiagram` for call order, `stateDiagram-v2` for states, `flowchart` for dependencies; both blocks use the same type so they compare side by side. Every participant/node name is copied verbatim from an identifier or status in the diff (`createOrder`, `PENDING`); a generic label like `API`, `DB`, or `Service` that is not in the code is not a node. Max ~12 nodes per diagram; draw only the part that changed. A new flow with no prior version → **After** only. Mermaid ends a statement at `;`, so no line of a diagram holds one (messages, `Note`, `alt`/`else`/`opt`/`loop` labels, aliases): write `,` or a second `Note`. A flowchart node label holding `(`, `[` or `{` goes in double quotes (`A["retry (3x)"]`). One broken line stops GitHub from rendering the whole block.
- **`## Rollout`** (conditional) — any of: a migration, `openapi.json` changed so another repo must regenerate, release order relative to a PR in another repo (write `owner/repo#N`), a new env var or service config, a manual step after deploy. One bullet per item, phrased as an action.
- **`## Risk`** — always written, one line: the tier from step 6a and the file or area that set it. High → add which part a human reviewer should read first.
- **`## Revert`** — always written. States whether a plain `git revert` of the merge commit undoes everything. When it does not, one bullet per extra step: the migration revert command (e.g. `yarn migration:revert`) and whether `down` loses data, a flag to turn off, env/config to roll back, data or queued jobs a revert leaves behind, a PR in another repo to revert first (`owner/repo#N`). Rollout holds the forward steps; Revert holds only how to undo them.
- **Test plan** — step 6's commands and review result. Commands actually run and their results, not a plan. Checkboxes on every line. Anything not run is written as `- [ ] UNVERIFIED:` with the reason, never dropped. A test written first that failed before the fix → quote its failure message.
- **`## Screenshots`** (conditional) — step 6e's `visual-qa` captured screenshots in this run (its report's `Screenshots:` folder). A PASS line alone shows the reviewer nothing, and a local path does not open on GitHub, so the last round's `<route>-375-light.png` and `<route>-1280-light.png` go up before the PR is created or edited, to the branch `pr-assets` under `<branch-slug>/` (the branch name with each `/` replaced by `--`), never into the PR branch:
  ```bash
  bash -c 'set -euo pipefail
  repo=$PWD tmp=$(mktemp -d); git worktree add --detach "$tmp"; cd "$tmp"
  if git ls-remote --exit-code --heads origin pr-assets >/dev/null; then git fetch -q origin pr-assets; git switch -q --detach FETCH_HEAD
  else git switch -q --orphan pr-assets-tmp; fi
  git rm -rq --ignore-unmatch "<branch-slug>"; mkdir -p "<branch-slug>"
  cp "<Screenshots folder>"/*-375-light.png "<Screenshots folder>"/*-1280-light.png "<branch-slug>/"
  git add "<branch-slug>"
  git diff --cached --quiet || git commit -qm "chore: screenshots for <branch>"
  git push -q origin HEAD:refs/heads/pr-assets || { git pull -q --rebase origin pr-assets && git push -q origin HEAD:refs/heads/pr-assets; }
  cd "$repo"; git worktree remove --force "$tmp"; git branch -qD pr-assets-tmp 2>/dev/null || true'
  ```
  Then one table row per route, linking `https://github.com/<owner>/<repo>/blob/pr-assets/<branch-slug>/<file>?raw=true`, which renders in private repos for anyone who can read the PR. A rerun replaces the folder's files; nothing changed is a success with no commit. The script exits non-zero (push rejected twice no write access, a protection rule) → no section, a Test plan line `- [ ] Screenshots not attached (<git's error>), local folder <path>`; the PR still goes out. `visual-qa` skipped (no web UI in the diff, Expo or React Native screens) or `UNVERIFIED` before any capture → no section; the Test plan line says why. Routes the reviewer saw only at other widths or in dark → still 375 and 1280 light, the rest stay in the local folder.
- **`## Out of scope`** (conditional) — related things deliberately left out, or limitations found. Name the issue if one exists.
- Length: the body, mermaid blocks and the screenshot table excluded, fits one screen (~25 lines). Over that → cut detail from Summary; it belongs in the issue.
- Tone: factual and specific (file names, functions, numbers). No promotional adjectives, no emoji other than the attribution footer, nothing repeated across two sections.

## Updating an open PR

- This run pushed commits → raise the `## Risk` line to the tier from 6a when that is higher, written as the Risk rule above says (a tier in the body that is already higher stays: a reviewer may have set it), and append this run's lines to the Test plan section under whatever heading the body gives it (add either section when the body has none).
- This run pushed commits that change a file or behaviour that Summary, `## Flow`, `## Rollout`, `## Revert` or `## Out of scope` describes, or add a file Summary does not list → in that section, rewrite the bullets or diagram those commits made wrong and add bullets for what they added, by the section rules above. Lines the diff did not produce (a note a person wrote, a reviewer's step) stay, and so does a section the new commits do not touch.
- This run pushed nothing, and a `- [ ] UNVERIFIED:` line is covered by a check in step 1's `statusCheckRollup` (the CI job runs what the line says was not run) that passed (`conclusion` `SUCCESS` on a check run, `state` `SUCCESS` on a status context) → replace the line with `- [x] <check name> (CI on <first 7 chars of step 1's headRefOid>) → pass`. A line no passing check covers stays. After a push those results describe the old head, so no line is ticked from them.
- `--issue N` is set and no `Closes` line names that issue → add one as the first line.
- Step 6e's `visual-qa` captured screenshots in this run → add the `## Screenshots` section, or replace the one there, as its section rule above says.
