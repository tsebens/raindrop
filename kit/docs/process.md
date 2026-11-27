# Development process

How work moves from an idea to `main`, and which agent does what. This is the spec the pipeline is built from: the role prompts in `.github/agents/`, the workflows in `.github/workflows/`, the shared action in `.github/actions/` and the dispatcher in `.github/scripts/` all implement what is written here. When they disagree with this document, this document wins and the implementation is a bug.

This document and those files are the **framework**: they are the same in every project that uses the pipeline. A project describes itself only through `CLAUDE.md` and the `.pipeline/` folder (see "The project contract"). A need that one project has is met there, never by editing the framework; a need every project has is a change to the framework, made once and copied to all of them.

The pipeline runs entirely as **GitHub Actions**. Each Claude role is a workflow job that runs the Claude Code CLI headless (`claude -p`) through the shared [`claude-role`](../.github/actions/claude-role/action.yml) action, on the owner's Claude subscription; the dispatcher is plain shell. Everything about the pipeline is a file in the repository except its secrets, its variables, its labels and the one scheduled task that notifies the owner.

## Principles

- **The repo is the source of truth.** Roles, labels, the state machine, the dispatcher and every trigger live in version control and change through pull requests into `dev`. A change to the pipeline deploys when it merges to `dev`.
- **The issues are the plan.** Concepts, design notes, decisions, milestones and arcs together are the project's roadmap. They are a first-class artifact, kept as carefully as the code.
- **Issues are the queue.** Work waits as an issue in a known state, never as a pending run. A missed event costs minutes, not work: the dispatcher's cron reconciles from the labels.
- **Labels are the only state agents touch.** Workflows fire on a label being *added*. The board, if there is one, is a projection of the labels, written by the dispatcher alone.
- **Instructions come from the branch the workflow ran from, never from the PR under review.** PR-triggered jobs use `pull_request_target`, which runs the base branch's workflow and checks out the base branch; the PR head is fetched as content. A PR cannot rewrite the instructions of the agent reviewing it, nor the script of the job that holds the token.
- **Agents check each other; the owner decides.** The owner sees the pipeline when it stops for a decision (`needs-human`) and when `dev` merges to `main`. Every stop notifies the owner and says what decision is needed and how to resume.
- **Bounded loops.** Every retry loop has a counter and an exit to the owner.

## The project contract

What a project provides. Nothing else about the project may appear in the framework files.

| Item | Required | What it is |
| --- | --- | --- |
| `CLAUDE.md` | yes | What the project is; the path of its **design doc** (the design source of truth); its conventions; its media folder, if issues reference images. Loaded by every role. |
| `.pipeline/check.sh` | yes | The project's headless checks (build, lint, tests). Exit 0 means green. Run by CI, which decides `ci-green` on it alone, and by the development and review roles. Writes logs to `$LOG_DIR`. |
| `.pipeline/setup/action.yml` | no | A composite action that installs the project's toolchain. It receives a `role` input (a role name, or `ci`) so it can skip what a role does not need. Run by CI and by every role before Claude starts. |
| `.pipeline/roles/<role>.md` | no | Project notes appended to that role's prompt: tools, layout, extra checks, extra arc kinds. They add knowledge; they never change labels, triggers or caps. Where they conflict with the role file, the role file wins. |
| `.pipeline/shared-paths` | no | Paths the dispatcher compares by exact path only (one per line, `#` comments). Default: `docs` and `tests`. See "Dispatcher", step 5. |

Projects add their own CI jobs in workflow files of their own. Only the framework's `ci.yml` applies `ci-green`, so anything that must gate a merge belongs in `.pipeline/check.sh`.

## Branches

| Branch | Purpose | Who writes |
| --- | --- | --- |
| `dev` | **Default branch.** Integration; every arc lands here; the pipeline deploys from here | Review agent, by squash-merging; the owner |
| `main` | Release branch, promoted by the owner | The owner, by merging `dev` |
| `arc/<issue>-<slug>` | One arc's work, branched from `dev` | The development agent (build, then rework) |

Rules:

- `dev` is the default branch so that issue-triggered and scheduled workflows run from it and pull requests default to it. `main` is the release branch by convention and branch rules.
- Arc branches are created from the head of `dev`, never from `main`. Never force-push.
- Before opening a PR, the development agent merges `dev` into the arc branch and re-runs the checks. If `dev` moves again before the PR merges, the review agent requests changes only when a trial merge conflicts or the PR's files intersect the files `dev` changed since the merge base (documentation-only intersections excepted); otherwise the stale base is a non-blocking note. The development agent (rework mode) integrates; the review agent never resolves conflicts.
- PRs into `dev` are **squash-merged** by the review agent, so `dev` reads as one commit per change and `dev → main` is a readable diff. The merged branch is deleted.
- Draft PRs are never touched by the pipeline.

## Identity

All roles act with the `PIPELINE_TOKEN` secret, a token belonging to the owner. Consequences: agent activity is not distinguishable from the owner's in history; a formal GitHub approval is impossible (an author cannot approve their own PR), so the review verdict is a review comment plus the `approved` label; and assigning the owner to an escalation does not notify them, so `notify.yml` does. A GitHub App token per role would fix all three and is a later secret swap, not a redesign.

## Roles

Seven roles. Five are Claude jobs, one is an interactive Claude session, and the dispatcher is deterministic code. The notifier (`notify.yml` and a Claude scheduled task) is not a role: it acts only on the owner's answers.

| Role | Runs as | Started by | Input | Output |
| --- | --- | --- | --- | --- |
| **Head developer** | Interactive session with the owner | Conversation | Ideas, feedback, plans | `concept` issues; `design` issues; `Decision:` issues |
| **Organization agent** | `role-organization.yml` | `concept` or `plan-rejected` added to an issue | The concept | A `## Proposed breakdown` comment; `plan-proposed` |
| **Plan-review agent** | `role-plan-review.yml` | `plan-proposed` added | The proposal | Arc issues (`blocked`; the dispatcher promotes) and `plan-approved`; or objections and `plan-rejected`; or questions for the owner |
| **Dispatcher** | `dispatch.yml`, shell | Any label change or close on issues and PRs; cron `*/30` | Labels | Unblocks arcs, claims up to the worker cap, starts development builds, projects labels onto the board |
| **Development agent** | `role-development.yml` | Build: `gh workflow run` from the dispatcher. Rework: `changes-requested` added to an `arc/*` PR | A `claimed` arc, or a sent-back PR | A PR into `dev` with a `## Handoff` comment; or a pushed fix with a `## Rework` reply |
| **Review agent** | `role-review.yml` | `ci-green` added to a PR into `dev` | The PR | `## Review: accepted` + `approved` + squash-merge; or `## Review: changes requested` + `rework:N` + `changes-requested`; or escalation |
| **Audit agent** | `role-audit.yml` | Hourly cron, gated to every `PIPELINE_REVIEW_INTERVAL` minutes and only when something happened; or by hand | The pipeline's own runs, transcripts and timelines since the last audit | A report comment on the standing "Pipeline health" issue; `design` proposals assigned to the owner |

### Head developer

Talks with the owner about features, fixes, feedback and future plans until each idea is solid, then writes one concept issue per idea: the problem, the intended behaviour, where it changes, constraints, what is explicitly out of scope, and how to verify it. Does not break the work down and does not write code. If the conversation settles an open design question, records it as a `Decision:` issue and in the design doc. Applying the `concept` label starts the organization job, so the head developer creates the issue first and labels it when the text is final.

Thinking that is not final lives in issues labelled `design`: a draft `Concept:` issue, or a `Design:` note (one per theme, thoughts accumulating as comments). `design` is inert: no workflow triggers on it. To hand off, the head developer, with the owner, removes `design` and adds `concept` (or, from a ripe `Design:` note, writes `Concept:` issues, and a `Decision:` where the design doc changes).

Non-text material (images, models, recordings) lives in the repository. An issue that needs some is preceded by a PR that only adds those files; the issue links them by commit permalink.

The head developer has no workflow; its prompt (`.github/agents/head-developer.md`) is for whatever hosts the owner's sessions.

### Organization agent

Reads the concept, the design doc, the open milestones and the open arcs. Decides whether the concept is one arc or several. For each proposed arc it writes a title as `M<n>.? · <name>` under an existing open milestone (the `<k>` is left for plan review to assign; if no milestone fits it proposes one, numbered as the highest `M<n>` among open and closed issues plus one, and escalates), a scope, headless acceptance criteria, `Touches:` (its blast radius, as exact file paths; a directory only if the arc touches every file in it) and `Blocked by:` (dependencies: `Arc N` within the plan or a real open arc's number, never a concept number). It computes overlaps against open arcs by those paths before proposing and chains any two arcs whose `Touches:` overlap. Open questions are marked **(approval)**, which the owner must answer before arcs exist, or **(decision)**, which become `Decision:` issues. Posts the breakdown as a comment and applies `plan-proposed` (removing `plan-rejected` on a retry). Creates no issues. Two rejections on one concept escalate instead of a third proposal.

### Plan-review agent

Checks the proposal against the concept and the design doc: fidelity, design consistency, size (one development job each), verifiability, dependencies, naming (only that the milestone exists and is open and its number is unique, or for a new milestone, unused; arc numbers are never a rejection reason). On approval it assigns each arc's `<k>` (next free under the milestone, open and closed sub-issues counted; plan review is serialised so this cannot race), creates the arcs as sub-issues of their milestones with `arc` and `blocked`, files `Decision:` issues and discovered work, and applies `plan-approved`. The dispatcher's Unblock step promotes unblocked arcs to `ready`. On rejection it comments objections and swaps `plan-proposed` for `plan-rejected`, which starts another organization job; a second rejection escalates instead.

A passing proposal with **(approval)** questions stops before any arc exists: plan review posts `## Plan review: questions for the owner` and applies `needs-human`. The owner answers in a comment, removes `needs-human` and re-applies `plan-proposed`; plan review writes the answers into the arcs and creates them. The owner may apply `plan-rejected` instead; that does not count toward the cap.

### Dispatcher

`.github/workflows/dispatch.yml` running `.github/scripts/dispatch.sh` (unit-tested by `test_dispatch.sh` in CI; dry-runnable from the Actions tab). Deterministic shell against the GitHub API, no Claude. It runs on every label change and close on issues and PRs (the primary clock: a merge or a new `ready` is handled within seconds) and on a 30-minute cron (recovery from a lost event). PR events use `pull_request_target`, so the workflow and script always come from `dev`; the job holds the token and must never run a PR's own copy of itself. Each run:

1. Exits immediately if the repository variable `PIPELINE_PAUSED` is `true`.
2. **Mirrors the board** (only with a board). Arcs whose board Status is Ready but which lack the `ready` label get it, so the owner can promote work from the board, **but only if the arc has no open blocker**. A board Status of Ready never overrides open blockers: such an arc is logged and left `blocked`, step 7 returns its card to Backlog, and step 3 promotes it once its blockers close.
3. **Unblocks.** For each `blocked` arc, if every issue in its `Blocked by:` line and in GitHub's native blocked-by dependencies is closed, swap `blocked` for `ready`. Blockers are read fresh from the API, never from the run's snapshot, and a read that cannot be trusted counts as an open blocker: a blocker that cannot be looked up, a body that cannot be read, a missing or blank `Blocked by:` line (write `none` for no blockers), a **malformed** line (any entry other than `none` or `#<digits>`), or an unreadable dependencies list. A malformed line also escalates: `needs-human`, owner assigned. Automation therefore never gives `ready` or `claimed` to an arc with an open blocker.
4. **Recovers orphaned claims** (before claiming, so a revert frees its slot first and `WORKER_CAP` is never exceeded). A `claimed` arc is an orphan if it has no open `arc/<n>-*` PR, its claim comment (the dispatcher's own, which names the run) is older than `ORPHAN_GRACE_MINUTES` (default 15), and that development run is no longer queued or in progress (with no run URL in the comment, any live development run counts). The dispatcher swaps `claimed` for `ready` and comments naming the dead run, with a hidden marker (`dispatcher:orphan-reverted`). If the marker is already there, the arc was orphaned before: it gets `needs-human` and the owner instead of a second revert. A failed run lookup counts as alive.
5. **Claims.** First drops a stray `ready` from any arc already `claimed` or `in-review`. In-flight count = open arcs labelled `claimed` or `in-review` (a PR awaiting review or rework still occupies its slice of `dev`). While in-flight is below `WORKER_CAP`: take the oldest `ready` arc whose `Touches:` do not overlap any in-flight arc, swap `ready` for `claimed`, start `role-development.yml` with `gh workflow run`, and comment the run URL on the arc. If the run cannot be started, revert to `ready`. Overlap is by prefix directory, except under the project's shared paths (`.pipeline/shared-paths`), which are compared by exact path only, so arcs name files there; an arc with no `Touches:` line counts as touching everything.
6. **Closes finished concepts.** Any open `concept` issue carrying `plan-approved` (and not `needs-human`) whose arcs, found by their `Concept: #<n>` line, are all closed is closed as completed; a concept with no arcs is never closed. This backstops the review agent.
   - **Closes finished milestones.** Any open milestone issue (title `M<n> · …`, not `needs-human`) with at least one sub-issue, all of them closed, is closed once the last sub-issue has been closed for `MILESTONE_QUIET_HOURS` (default 24), so a milestone still receiving arcs stays open between them. Whoever files new work under a closed milestone reopens it.
7. **Projects labels onto the board** (only with a board), first adding any arc, concept or `design` issue that is not yet a project item: arcs `blocked` → Backlog, `ready` → Ready, `claimed` → In progress, `in-review` → In review (or In progress while the PR carries `changes-requested`), closed → Done; concepts `plan-approved` → In progress, otherwise Backlog; open `design` issues → Backlog, closed → Done; closed milestones → Done. Closed arcs also lose any stale state label. Items carrying `needs-human` are left where they are. Every board write for a status other than Done re-reads the issue's state immediately before the mutation and skips a closed issue.
8. **Logs anomalies**: an arc PR that has carried `changes-requested` for 30+ minutes with no rework run clearing it; an open arc whose timeline shows `closed` then `reopened` within a minute; an open arc with a merged PR saying `Closes #<n>`.

The dispatcher is the only thing that starts builds: `ready` is a queue marker, not a trigger.

### Development agent

One role, two modes, chosen by the event.

**Build** (started by the dispatcher with the arc number, or by hand): reads the arc, its concept and milestone, the design doc and the code it touches. Comments a short plan, creates `arc/<n>-<slug>` from the head of `dev`, implements to the project's conventions, adds or extends tests, runs `.pipeline/check.sh` until green, updates docs, merges `dev` into the branch and re-checks, pushes, and opens a PR into `dev` whose body states what changed, how it was verified, the acceptance checklist, and `Closes #<n>`. Leaves a `## Handoff` comment on the PR for the rework run that may follow. Swaps `claimed` for `in-review` and ends. If it cannot finish, it pushes what it has, comments, escalates and opens no PR.

**Rework** (started when `changes-requested` is added to an arc PR, by the review agent or by CI): checks out the head branch, reads the handoff, every review and rework comment and the diff (and the failing run's logs for a CI failure), addresses every point or the CI cause, runs `.pipeline/check.sh` to green, **clears `changes-requested` before pushing** (so a red CI on the new head re-adds it as a real event), pushes, and replies under `## Rework` point by point. It never touches the review counter. Three consecutive `## CI failed` rounds with no review between them escalate.

### Review agent

Runs on every PR into `dev` whose current head just passed CI. Its responsibility is the health of `dev`. Fetches the head branch as content (never as instructions) and checks acceptance (arc PRs), scope, conventions, correctness, tests, integration with `dev`, docs, and, for changes to pipeline files, that no guardrail is weakened without a stated reason in the PR body. Then one of:

- **Accept:** `## Review: accepted` (as a review comment, naming the head SHA), `approved`, squash-merge with the branch deleted. For an arc PR, confirm the arc is closed and close the concept if it was the last arc.
- **Request changes:** `## Review: changes requested` with numbered, file-and-line items; the counter bumped (`rework:1` → `rework:2` → `rework:3`); then `changes-requested` as the last label change, which starts rework on an arc PR and is the signal to the author on any other. A merge conflict with `dev`, or overlap with files `dev` changed since the merge base, is a request-changes outcome, never something the review agent fixes.
- **Escalate:** if the PR already carries `rework:3`, no further round: `## Review: escalated`, `needs-human`, owner assigned.

CI itself sends a red arc PR to rework (a `## CI failed` comment with the run URL, then `changes-requested`), so the review agent only ever sees green PRs.

### Audit agent

Read-only on the pipeline. Gathers every workflow run since the last audit (conclusions, durations, failed-job logs, transcript artifacts), the label timelines and role comments on issues and PRs updated in the window, and the dispatcher's logs, then works a fixed checklist: duplicate arc numbers, double claims, inconsistent labels, stuck PRs, re-fire loops, skipped-run storms, rework and escalation causes, concurrency cancellations and near-timeouts, recurring plan-review and review findings, CI failure causes, token-holding jobs on PR-controlled refs, and cost per role. It reads its own previous reports for trends and to avoid re-filing. Output: one comment per audit on the standing **"Pipeline health"** issue (first line `<!-- audit: <ISO> -->`, the next run's watermark), and for each actionable finding a `Concept:` issue labelled **`design`**, assigned to the owner, with the evidence. Being `design`, a proposal starts nothing: the owner and the head developer discuss it and promote it to a concept if they agree. A proposal that belongs in the framework says so, so the fix is made once for every project. The auditor applies no other label, edits no files, renumbers or closes nothing, and escalates only for a token-holding job on PR code, a runaway, or runs burning with nothing merging.

The cron runs hourly as a floor; a shell gate enforces the real interval from `PIPELINE_REVIEW_INTERVAL` (default 360 minutes; a schedule cannot read variables) and skips when nothing has changed since the watermark.

## Escalations

Every stop for the owner is a comment in one shape (`.github/agents/README.md`, "Escalating to the owner"): the role, the one question, short context, numbered options with their consequences, a recommendation, and **To resume**, the exact label change that restarts the pipeline once the owner has decided. The heading is `## Escalation`, or a role's own heading where the role file names one (`## Plan review: questions for the owner`, `## Review: escalated`). The fixed shape is what lets the owner, the head developer, or a tool acting for the owner, take in a stop at a glance and resume it correctly.

## Issues and labels

### Issue kinds

| Kind | Title | Label | Created by | Parent |
| --- | --- | --- | --- | --- |
| Concept | `Concept: …` | `concept` | Head developer | None |
| Milestone | `M<n> · <name>` | none | The owner or head developer. Closed by the dispatcher once every sub-issue is closed (after a quiet period); reopened by whoever files new work under it | None |
| Arc | `M<n>.<k> · <name>` (`<k>` assigned by plan review at creation) | `arc` | Plan-review agent (or the head developer, by hand) | Its milestone |
| Design note | `Design: …`, or a draft `Concept: …` | `design` | Head developer; audit agent (pipeline proposals) | None |
| Decision | `Decision: …` | `decision` | Anyone | None |
| Discovered work | Free-form | `arc` once scoped | Any agent that finds it | Its milestone |

Milestone numbers are unique and never reused. The next one is the highest `n` among all `M<n> ·` issues, open and closed, plus one (`gh issue list --state all --search 'M in:title'`). Plan review checks a proposed new number is unused and that no two issues hold the target milestone's number; a duplicate escalates.

### Arc body

Plan review writes every arc with these lines, which the dispatcher and later roles parse:

```
Scope: …
Acceptance:
- [ ] …
Touches: <exact paths, comma-separated>
Blocked by: none | #12, #15
Concept: #<n>
Size: XS | S | M | L
Manual: <optional>
```

### Labels that drive automation

Every workflow fires on a label being **added**; a label already present fires nothing. Applying a label is starting a job.

| Label | On | Meaning | Added by (starts) | Removed by |
| --- | --- | --- | --- | --- |
| `design` | issue | Still being thought through, or a pipeline proposal. Inert. Remove it and add `concept` to hand off | Head developer; audit agent | Head developer, with the owner |
| `concept` | issue | A concept issue, ready for breakdown | Head developer (starts organization) | never |
| `plan-proposed` | concept | Breakdown awaits plan review | Organization agent; the owner after answering questions (starts plan review) | Plan-review agent |
| `plan-rejected` | concept | Breakdown sent back; counts toward the plan cap unless the owner applied it | Plan-review agent; the owner (starts organization) | Organization agent |
| `plan-approved` | concept | Arcs created; concept closes with its last arc | Plan-review agent | never |
| `arc` | issue | A unit of work | Plan-review agent | never |
| `blocked` | arc | Waits on `Blocked by:` issues | Plan-review agent | Dispatcher |
| `ready` | arc | Queued for the dispatcher | Dispatcher, the owner | Dispatcher (claim; also drops a stray `ready` from a claimed/in-review arc) |
| `claimed` | arc | A development build has it | Dispatcher | Development agent |
| `in-review` | arc | Has an open PR | Development agent | Dispatcher, when the arc closes |
| `ci-green` | PR | CI passed on the current head | CI workflow, with the token (starts review) | CI workflow, on the next push |
| `changes-requested` | PR | Rework needed | Review agent, or CI on a red arc PR (starts rework on arc PRs) | Development agent (rework), before its push; review agent on a later accept |
| `rework:1` `rework:2` `rework:3` | PR | Review rounds so far | Review agent | never (replaced) |
| `approved` | PR | Review passed | Review agent | never |
| `decision` | issue | A recorded design decision | Anyone | never |
| `needs-human` | any | Pipeline stopped here; the owner decides (notifies them) | Any agent, with the owner assigned | The owner |

### Board projection

The board is optional: set the repository variable `PIPELINE_PROJECT_NUMBER` to a user project of the repository's owner to have one. The dispatcher is the only writer of its Status, and never writes an open status onto a closed issue. Agents never update the board; the owner may, and the dispatcher mirrors a manual move to Ready back onto the `ready` label when the arc has no open blocker.

**Ready holds arcs only.** It is the dispatcher's queue. Work that needs a person (a decision, files only the owner has, a manual check) stays in **Backlog** with that person assigned.

| Board Status | Concept | Arc | Milestone, human task |
| --- | --- | --- | --- |
| Backlog | Awaiting breakdown or plan review; any open `design` issue | `blocked` | Open; a human task carries its assignee |
| Ready | Not used | `ready` | Not used |
| In progress | `plan-approved`, arcs in flight | `claimed`, or `in-review` with `changes-requested` on the PR | A milestone with arcs in flight (set by hand) |
| In review | Not used | `in-review`, PR awaiting CI or review | Not used |
| Done | Closed | Closed | Closed |

## State machine

### Concept

```
concept added ─► organization agent ─► plan-proposed ─► plan-review agent
                                                            │
             ┌──────────────────────────────┬───────────────┤
             ▼                              ▼               ▼
      plan-rejected (×1)        (approval) questions   plan-approved → arcs exist
             │                  → needs-human → owner answers,
             ▼                    re-applies plan-proposed
      organization agent ─► plan-proposed ─► plan-review agent
                                                            │
                            ┌───────────────────────────────┤
                            ▼                               ▼
                     plan-rejected (×2) → needs-human  plan-approved
```

### Arc

```
blocked ──(blockers closed)──► ready ──(dispatcher, cap)──► claimed ──(build)──► in-review
                                                                                    │
                                          ┌─────────────────────────────────────────┤
                                          ▼                                         ▼
                              CI green → ci-green → review agent       CI red → changes-requested → rework
                                          │                                         │
                ┌─────────────────────────┼─────────────────────┐                   │
                ▼                         ▼                     ▼                   │
         approved, merged         changes-requested        rework:3 already         │
         arc closed, Done         rework:n+1               → needs-human            │
                                          │                                         │
                                          ▼                                         ▼
                                       rework ──(clear label)──► push → CI ─────────┘
```

## Triggers

| Workflow | Event | Condition (`if:`) |
| --- | --- | --- |
| `role-organization.yml` | `issues.labeled` | label is `concept` or `plan-rejected`; issue lacks `needs-human`, `plan-proposed`, `plan-approved` |
| `role-plan-review.yml` | `issues.labeled` | label is `plan-proposed`; lacks `needs-human`, `plan-approved` |
| `dispatch.yml` | `issues` labeled/unlabeled/closed/reopened; `pull_request_target` labeled/unlabeled/closed; cron `*/30`; manual (dry run) | — |
| `role-development.yml` | `workflow_dispatch(arc)` (build); `pull_request_target.labeled` (rework) | rework: label is `changes-requested`; base `dev`; head `arc/*`; same-repo head; lacks `needs-human` |
| `role-review.yml` | `pull_request_target.labeled` | label is `ci-green`; base `dev`; same-repo head; not draft; lacks `needs-human` |
| `role-audit.yml` | cron `17 * * * *`; manual (`force`) | gate: `PIPELINE_REVIEW_INTERVAL` minutes elapsed and activity since the watermark |
| `ci.yml` | `push` to `dev`/`main`; `pull_request` | — |
| `notify.yml` | `issues.labeled`; `pull_request_target.labeled` | label is `needs-human` |

Every job except CI and the notifier also requires `vars.PIPELINE_PAUSED != 'true'`, has a `concurrency` group per issue or PR (plan review's is repository-wide, so arc numbering cannot race), and a `timeout-minutes`.

Notes:

- **Workflow source.** `issues`, `schedule` and `workflow_dispatch` workflows run from the default branch (`dev`). `pull_request_target` runs the base branch's workflow (also `dev`) and checks out the base branch; the role fetches the PR head as content. `pull_request` (CI only) runs the PR's own merge commit, which is acceptable for CI because it carries no instructions and uses the token only for its label steps.
- **Token choice.** Events made with a workflow's own `GITHUB_TOKEN` do not start other workflows. Every label an agent applies, and the `ci-green`/`changes-requested` labels CI applies, go through `PIPELINE_TOKEN`, so the chain continues.
- **`claude-role`** runs the project's setup if any, then `claude -p` with `--permission-mode acceptEdits`, an explicit `--allowedTools` list, `--strict-mcp-config` (no project MCP servers), the role README + role file + project notes as appended system prompt, and the run context as the user message. It fails the job on an empty token or an error result, and uploads the full transcript as an artifact.
- **Fork PRs** never run role jobs (same-repo head condition); CI skips its label steps for them.

## Notifying the owner

Adding `needs-human` starts `notify.yml`, which POSTs to the API trigger of a Claude **scheduled task**. The task has no schedule of its own; each call opens a fresh Claude session and a push notification to the owner's phone.

- **What is sent:** the repository, the issue or PR number, whether it is an issue or a PR, and the label (`reason`). Nothing else. The workflow checks nothing out and carries no instructions, so it is safe on `pull_request_target`. It makes one attempt and never retries, because every successful call opens a session.
- **What the session does:** it reads the issue or PR itself from GitHub, taking only the number and the reason from the payload, which arrives marked untrusted. It shows the owner the latest escalation (question, options, recommendation), discusses it if asked, and carries out the decision with the escalation's **To resume** line and the label conventions in this document. Every comment it posts says it was relayed from the owner. It changes no code and opens no PR.
- **Who else can answer:** anyone with the labels. The owner can answer by hand on GitHub instead; the session is a convenience, not a step.
- **Until it is set up:** with either secret missing, `notify.yml` logs a skip and passes, and the stops still work as labels.

## Worker pool

There is no native "at most N runs" setting in Actions (`concurrency` groups hold one pending run and cancel the rest), so the pool is the dispatcher's claim step. `WORKER_CAP` is a repository variable, default **2**. Raising it buys throughput and merge conflicts in equal measure; the `Touches:` overlap check and the organization agent's dependency chains are what make a higher cap safe.

## Guardrails

- `PIPELINE_PAUSED=true` (repository variable) stops every role job and the dispatcher at the `if:`. Running jobs finish; nothing new starts.
- Every job has a `timeout-minutes`; a stuck agent dies, it does not spin.
- Loop caps: 2 plan rejections, 3 review rounds, 3 consecutive CI failures. Each exits to `needs-human`, which assigns the owner.
- Agents never create labels; the label set is fixed here.
- `needs-human` is terminal for automation. The owner clears it and applies the label the escalation's **To resume** line names.
- Discovered work during an arc becomes a new issue, labelled `arc` and `blocked`, under the right milestone. It is never a TODO in code or scope creep in the current PR.
- Role prompts, workflows, `.pipeline/` and this document change only through PRs into `dev`, like code. The review agent reads pipeline changes against the spec on `dev` and flags weakened guardrails; a PR touching pipeline files states its reason in the body.
- Jobs that hold the token (`dispatch.yml`, every role) run only code from `dev`: `pull_request_target`, never `pull_request`.

## Setup

See the kit's `README.md` for installing the framework into a repository. What lives outside the files:

- **Secrets:** `CLAUDE_CODE_OAUTH_TOKEN` (output of `claude setup-token`; runs bill to that subscription) and `PIPELINE_TOKEN` (issues and pull requests read/write, contents write, workflows; projects read/write if there is a board; classic `repo` + `workflow` (+ `project`) also works). For notifications: `HUMAN_NOTIFY_URL` and `HUMAN_NOTIFY_TOKEN`, the fire URL and bearer token of the scheduled task's API trigger.
- **Variables:** `PIPELINE_OWNER` (the owner's GitHub login; required), `WORKER_CAP` (2), `PIPELINE_PAUSED` (`false`), `PIPELINE_REVIEW_INTERVAL` (minutes between audits; 360), `PIPELINE_PROJECT_NUMBER` (optional board).
- **Labels:** the table above.
- **Scheduled task:** no schedule, a fresh session per fire, push notifications on, the repository attached. Its prompt is the liaison described under "Notifying the owner".
- **Branches:** `dev` default; branch protection on `dev` (PRs only, CI required) and `main` (PRs from `dev`, merged by the owner).

## Open items

- **Priority.** The dispatcher claims the oldest ready arc. A priority label (or field) that orders the claim queue is wanted, not built.
- **Identity.** A GitHub App token per role, for distinguishable history and real approvals.
- **Owner gates before a PR.** Some projects want the owner to sign off on a result before it becomes a PR (the reference project's "look gate" for rendered assets). That needs its own labels and a dispatcher rule (a waiting arc holds its `Touches:` but no worker slot), so it is a framework feature to design once, not a project addition.
- **`PIPELINE_PAUSED`.** Works, but is clumsy to flip; a better pause control is wanted.
