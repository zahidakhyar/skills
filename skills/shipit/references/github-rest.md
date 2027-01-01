# GitHub over REST

Claude Code cloud sessions reject GitHub's GraphQL endpoint: `gh` answers `HTTP 403: GitHub GraphQL is not available from Claude Code sessions`. REST still works. Most `gh` subcommands use GraphQL, so they fail there: `gh pr *`, `gh issue *`, `gh repo view`, `gh label list`, `gh project *`, `gh search issues|prs`, `gh release view`, and `gh release create --verify-tag`. `gh run *`, `gh workflow *` and `gh api repos/...` work.

After the first such 403 (or when `CLAUDE_CODE_REMOTE=true`), use the forms below for the rest of the run. The same forms work on a local machine too. That 403 is not an authentication problem: never answer it with `gh auth login` or another token.

`{owner}/{repo}` is filled in by `gh` from the checkout's remote. It cannot resolve the remote (`none of the git remotes ... point to a known GitHub host`) → write `owner/repo` out. `gh ... -R owner/repo` becomes `repos/owner/repo/...`.

## Read

| Instead of | Use |
|---|---|
| `gh repo view --json nameWithOwner,defaultBranchRef,hasIssuesEnabled` | `gh api 'repos/{owner}/{repo}' -q '{full_name, default_branch, has_issues}'` |
| `gh pr list --head <branch> --state all` | `gh api 'repos/{owner}/{repo}/pulls?state=all&head=<owner>:<branch>'` (`head` needs the owner, or GitHub ignores the filter; `/` in the branch is fine, encode `&`, `#`, `+`) |
| `gh pr view <N> --json ...` | `gh api 'repos/{owner}/{repo}/pulls/<N>'` |
| `--json files` / `commits` | `gh api --paginate 'repos/{owner}/{repo}/pulls/<N>/files'` / `.../commits` |
| `gh pr diff <N>` | `gh api 'repos/{owner}/{repo}/pulls/<N>' -H 'Accept: application/vnd.github.diff'` |
| `gh pr checks <N>`, `--json statusCheckRollup` | both `gh api --paginate 'repos/{owner}/{repo}/commits/<head sha>/check-runs' -q '.check_runs[] \| [.name, .status, .conclusion] \| @tsv'` and `gh api 'repos/{owner}/{repo}/commits/<head sha>/status' -q '.statuses[] \| [.context, .state] \| @tsv'` |
| `--json reviewDecision` | `gh api --paginate 'repos/{owner}/{repo}/pulls/<N>/reviews'`, the newest `APPROVED` or `CHANGES_REQUESTED` per reviewer |
| `gh issue view <N>` | `gh api 'repos/{owner}/{repo}/issues/<N>'` |
| `gh issue list --state open [--assignee <login>]` | `gh api --paginate 'repos/{owner}/{repo}/issues?state=open[&assignee=<login>]' -q '.[] \| select(.pull_request \| not)'` (the endpoint returns PRs too) |
| `gh issue list --search "<text> in:title"`, `gh pr list --search` | `gh api -X GET search/issues -f q='repo:<owner>/<repo> is:issue is:open in:title <text>'` (`is:pr` for PRs). Refused → the list above, filtered with `jq` |
| `gh pr list --search "review-requested:@me"` | `gh api --paginate 'repos/{owner}/{repo}/pulls?state=open'`, keep those whose `requested_reviewers[].login` is `gh api user -q .login` |

Field names differ:

| `--json` field | REST |
|---|---|
| `state` (`OPEN`, `CLOSED`, `MERGED`) | `state` (`open`, `closed`); merged means `merged_at` is not null |
| `url` | `html_url` (`url` is the API address) |
| `isDraft` | `draft` |
| `baseRefName`, `headRefName`, `headRefOid` | `base.ref`, `head.ref`, `head.sha` |
| `mergedAt`, `mergeCommit.oid` | `merged_at`, `merge_commit_sha` (on an open PR this is a test merge, not a merge) |
| `isCrossRepository` | `head.repo.full_name` differs from `base.repo.full_name`, or `head.repo` is null |
| `closingIssuesReferences` | none: match the closing keywords in `body` |

## Write

Bodies always come from a file: `-F body=@<file>`.

| Instead of | Use |
|---|---|
| `gh pr create --base <base> --title <title> --body-file <file> [--draft]` | `gh api 'repos/{owner}/{repo}/pulls' -f base=<base> -f head=<branch> -f title='<title>' -F body=@<file> [-F draft=true] -q .html_url` |
| `gh pr edit <N> --body-file <file>` | `gh api -X PATCH 'repos/{owner}/{repo}/pulls/<N>' -F body=@<file> -q .html_url` |
| `gh pr comment <N>`, `gh issue comment <N>` | `gh api 'repos/{owner}/{repo}/issues/<N>/comments' -F body=@<file> -q .html_url` |
| `gh issue create` | `gh api 'repos/{owner}/{repo}/issues' -f title='<title>' -F body=@<file> -q '{number, html_url}'` |
| `gh issue close <N> --comment` | the comment call above, then `gh api -X PATCH 'repos/{owner}/{repo}/issues/<N>' -f state=closed -f state_reason=completed` |
| `gh release create <tag> --verify-tag --notes-file <file>` | `gh api 'repos/{owner}/{repo}/git/ref/tags/<tag>'` must succeed, then `gh api 'repos/{owner}/{repo}/releases' -f tag_name=<tag> -f name=<tag> -F body=@<file> -q .html_url` |

## Cloud-only routes

GitHub's own REST API has no form for these. The cloud session's proxy adds them, and its GraphQL 403 message names them; on a local machine they answer 404, so use the `gh` command there.

| Instead of | Use |
|---|---|
| the `reviewThreads` query | `gh api 'repos/{owner}/{repo}/pulls/<N>/ccr/review_threads'` (match `comment_ids` with the REST comment ids) |
| `resolveReviewThread` | `gh api -X POST 'repos/{owner}/{repo}/pulls/<N>/ccr/comments/<comment id>/resolve'` |
| `gh pr ready <N>` | `gh api -X POST 'repos/{owner}/{repo}/pulls/<N>/ccr/ready_for_review'` |
| `gh pr ready <N> --undo` | `gh api -X POST 'repos/{owner}/{repo}/pulls/<N>/ccr/convert_to_draft'` |

The 403 message lists a different route → follow the message. A route fails → use a GitHub tool of this session (`mcp__github__*`) that does the same. None → put it in the output as a step for the user, with the PR or thread link.

A new PR that must be a draft needs no toggle: pass `-F draft=true` when creating it.

## No form at all

Project boards (`gh project *`) exist only in GraphQL. Put the change in the output as a step for the user.
