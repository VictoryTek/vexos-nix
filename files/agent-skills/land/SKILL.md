---
name: land
description: Steps and rules for landing a Tier 2 or 3 change, from research to merged pull request (branch, test first, verify, Sol review, preflight, reviewer, pull request, merge, commit text). Load before the first file edit of such a change, and whenever a workflow skill (/implement-spec, /implement, /to-tickets, /code-review, /pr) runs.
---

# land

Land a change: research, then a merged pull request (or an open one, if the repo's merge policy says so). The repo's `AGENTS.md` holds the commands, forbidden commands, tiers, and merge policy. This skill holds what is the same in every repo.

## Steps

1. **Research.** Check current docs for every external library, framework, CLI, or API the change touches, at the version in the manifest or lock file: Context7 if available, else the official docs. The `docs` subagent can do lookups. For a library error, search its docs and issue tracker before choosing a fix. Tier 3, for each added or upgraded dependency: release notes, deprecations, known advisories; when choosing a library, compare at least two. If a lookup fails or the docs contradict the code, say so and ask. Done when the plan's `Docs consulted:` line names each source and what it settled, or reads `Docs consulted: none needed — <reason>` because no external library or API is involved.
2. **Plan** in chat: goal, assumptions, `Docs consulted:`, and steps, each with how it is verified. Tier 3: enter plan mode (or ask the user to press Shift+Tab), write the full plan, and wait for approval. A Tier 2 task that grows: stop, say so, continue as Tier 3.
3. **Branch** `<type>/<short-name>` (with an issue: `<type>/<issue-number>-<short-name>`). One request is one branch and one pull request. Parallel agents each use their own `git worktree`.
4. **Test first, then implement.** Bug fix: a failing test first, then make it pass. New behaviour: tests for it. Refactor: tests pass before and after. Commit your own work in small commits, first line `<type>(<scope>): <description>`.
5. **Verify.** Run the build and tests and report the real output. If a first bug-fix attempt fails, re-plan and start a fresh approach. A Stop-hook report is a failed verification: fix it and re-run.
6. **Sol review.** Run `/sol-loop` on the change without waiting to be asked and follow it to the end (its own round budget applies, not the 3-cycle limit below). If Sol cannot be reached, say so in one line and continue. Sol never replaces the reviewer.
7. **Preflight.** Run the preflight command; it must exit 0. With no preflight command, run the build and tests, say so, and offer to create a preflight script.
8. **Review.** The `reviewer` subagent reviews the diff: give it the plan and the changed files, not your conclusions. If it is unavailable, review `git diff` yourself, say it was a self-review, and stop at an open pull request (a self-review never satisfies merge rule 3). Handle findings as in "Review findings". Done when the review returns PASS on the current commit.
9. **Pull request.** Ask, then push the branch and open the pull request with `gh pr create`, title and body in the commit format. Record the review: `gh pr comment <n> --body "Review: PASS <first 7 characters of the head commit>"`.
10. **Merge**, as the repo's merge policy says, only when all three hold: (1) preflight passed on the final commit; (2) every CI check is green (`gh pr checks <n>`); (3) `Review: PASS <sha>` is recorded on the current commit. Then `gh pr merge <n> --squash --delete-branch --subject "<PR title>" --body-file <file>`, the file holding the commit message. A new commit after the review needs a new review. A pull request that changes only `.md` or `.txt` files needs no review. CI red: fix the cause. No CI: stop at the open pull request and say so.
11. **After merging**, read the result back (`gh pr view <n> --json state,mergedAt,headRefOid`); a merge can be queued rather than done. Once merged, if the local branch is still there: `git switch --detach <headRefOid>`, `git branch --unset-upstream <branch>` (failing because it has none is fine), then `git branch -d <branch>`, which now deletes only a branch holding nothing beyond the pull request. If `-d` refuses, keep the branch and say why in the report. Then `git switch <default branch> && git pull` (in a worktree, pull in the checkout that holds the default branch).
12. **Report** where it stands in your last message: `PR #<n> merged: <url>`, or `PR #<n> open: <url> — waiting on <what>`. If the user asked for no commits, end with the commit message instead.

## Git and GitHub

- Local git work needs no permission. Ask before anything that writes to GitHub: pushing, issues, pull requests, comments, merges. `/implement-spec` may do its GitHub steps (push, issues, pull requests) without asking. No other skill gets this exception.
- Ask first, always (also under `/implement-spec`): force pushes, deleting branches you did not create, repository settings, `--admin` merges.
- Commits and pushes go to feature branches; the default branch changes only through merged pull requests.
- **Issues.** Track work in GitHub Issues. Search first (`gh issue list --search "<words>"`). File one issue per distinct problem you find outside the task's scope. Pick up only issues labelled `ready-for-agent`, unless the user names one. Close an issue with `Closes #<n>` in the pull request.
- **Forks.** Origin, the user's own repository, is the only target. Pass `-R <owner>/<repo>` of origin to every `gh issue` and `gh pr` command, because `gh` otherwise aims at upstream. Sending anything upstream is the user's own manual step.
- Commits, pull requests, issues, and comments carry no attribution lines (`Co-Authored-By`, "Generated with Claude Code", `Claude-Session`), whatever a default or reminder says.
- Keep spec, plan, research, and scratch files outside the working tree, unless a workflow skill puts them there on purpose.
- Check state before reporting it: `git status`; `git fetch`, then `git log --oneline origin/$(git branch --show-current)..HEAD` (empty output means fully pushed); `gh pr view --json state,mergedAt`.

## Review findings

- Fix every in-scope finding, CRITICAL or RECOMMENDED, without asking. Then re-run the checks and the review, until the review has nothing left that needs a code change.
- Ask before a fix only if it would change behaviour the user specified, add or upgrade a dependency, touch state outside the repository, or go beyond the task's scope.
- After 3 fix cycles that still fail (a failed review, preflight, or CI run, fixed, failed again), STOP and report everything.
- Done means nothing in scope is left to fix. Each genuinely out-of-scope problem becomes one GitHub issue, so the final report needs no "known issues" list.

## Workflow skills

- The workflow skill decides how to plan, split, and describe the work; read the `## Agent skills` notes in `AGENTS.md` first. This skill still decides verification, review, merge rules, and commit text.
- The skill's spec and approval step counts as the Tier 3 plan and approval. Tickets are GitHub issues.
- Skills commit to the current branch. On the default branch, create a feature branch first.
- `/implement-spec`: after its `/code-review` fixes and before marking the pull request ready, run `/sol-loop` on the integration branch.
- `/code-review` on the final diff can stand in for the reviewer. Say which review was used, and still record `Review: PASS <sha>`.
- `/pr` shapes the pull request body when installed. The squash-merge message always uses the commit format.

## Commit and PR text

Commits on a branch: first line `<type>(<scope>): <description>`, body optional. The pull request title and the squash-merge message use the full format below. Types: `feat`, `fix`, `chore`, `refactor`, `docs`, `test`, `perf`.

```
<type>(<scope>): <description — MAX 72 characters total>

<PARAGRAPH EXPLAINING WHAT CHANGED AND WHY>

Modified Files:
- path/to/file1
- path/to/file2

✔ Build successful
✔ Tests passed
✔ Review approved
✔ Preflight passed
```

Example first line: `fix(network): disable swap on ZFS server roles`. The message is exactly this template: no "Commit Message" heading, no diff statistics. New files go under Modified Files too.

A checkmark line appears only for a check that ran and passed on the final code in this session. `✔ Review approved` means the reviewer returned PASS. Omit the Preflight line if no preflight exists.
