# raindrop: design

Status: **draft**. Open questions are marked **(open)** inline and collected at the end.

## 1. What raindrop is

raindrop is the owner's workspace for directing LLM agent developers. It is not an IDE: nobody writes, lints or debugs code in it. It is where the owner talks to the agents that shape a project (the head developer, an asset designer), sees what the pipeline needs from them, and answers it.

It is a **lens over GitHub**. The development pipeline (`kit/docs/process.md`) runs on GitHub issues, labels and Actions, and keeps running whether raindrop is open or not. raindrop reads and writes that same state; it never keeps a second copy of the roadmap.

### The problem it solves

The pipeline already works. The bottleneck is the owner's interface to it:

1. **Conversations.** The owner keeps several long-lived head-developer chats going at once, one per topic, plus chats for other roles, across several projects. In a general chat app these are one flat list.
2. **Escalations.** When the pipeline stops (`needs-human`), the owner has to notice, find the issue, rebuild the context, decide, and then apply the right label to resume. Each step is friction, and a wrong label stalls the work.

Secondary goals: shorten the latency between an issue being filed and its next step, and give the pipeline's coordination more structure (for example, milestone names colliding when two organizers run at once).

### Who it is for

One person: the owner. Single-user by design (see 8.4 on why).

## 2. Principles

- **GitHub is the source of truth.** Issues, labels, milestones, PRs and repository files are the project's state. raindrop stores only what GitHub cannot hold: chats, how they are grouped, role layouts, memory, the archive.
- **The pipeline does not depend on raindrop.** Until phase 3, every pipeline role keeps running in GitHub Actions. raindrop going down costs the owner convenience, never work.
- **The framework stays agnostic.** raindrop understands the kit's spec (labels, escalation format, state machine), not any one project. Project specifics reach it the way they reach the pipeline: through the project's repository.
- **Reachable from anywhere.** It runs as a hosted service, so the owner can pick it up from a phone, as they do with the Claude app today.
- **Formalize, don't reinvent.** Build what the current workflow already does by hand, so that every feature replaces a known chore.

## 3. Concepts

| Concept | What it is | Where it lives |
| --- | --- | --- |
| **Project** | One GitHub repository that runs the pipeline kit. One project = one repo | raindrop (repo link, settings) |
| **Role** | A kind of agent the owner works with: prompt, tools, layout, chat lifecycle | Prompt in the repo (`.github/agents/<role>.md`); layout and lifecycle in raindrop **(open: or the repo)** |
| **Group** | A named bucket of chats within a role ("physics", "UI", "future work") | raindrop |
| **Chat** | One conversation with one role, backed by a resumable Claude Code session | raindrop (transcript, session id, title, group) |
| **Elevation** | An issue or PR carrying `needs-human`, with its escalation comment | GitHub; raindrop indexes it and attaches an ephemeral chat |
| **Memory** | What a role remembers across chats in a project: small text files the agent reads and writes | raindrop volume, per project and role **(open: or the repo)** |
| **Archive** | Closed chats, kept for a retention period, then deleted | raindrop |

### 3.1 Roles

A role bundles:

- **Prompt:** the role file from the project's repository, plus the kit's shared conventions. Interactive roles (head developer, asset designer) are defined the same way as pipeline roles, so a project's roles are all in one place.
- **Tools:** what its sessions may do. The head developer can read the repo and create and label issues. An asset designer can also generate images and commit media.
- **Layout:** which panels its chats show (section 5.3).
- **Lifecycle:** *persistent* (chats live until the owner archives them, and can be grouped) or *ephemeral* (chats close themselves when the matter is settled; used for elevations).

Every instance of a role shares that role's layout; there is no per-chat layout.

### 3.2 Chats

- A chat is titled automatically from what is being discussed, as general chat apps do, and the owner can rename it.
- A chat belongs to a project, a role and at most one group.
- Replying to a chat resumes its Claude Code session. Long sessions are compacted by the harness.
- **Closing:** the owner can archive any chat. An ephemeral chat archives itself when its agent judges the matter settled (an elevation answered and resumed). Archived chats are deleted after a retention period **(open: how long; 30 days proposed)** and can be restored until then.

### 3.3 Elevations

An elevation is the pipeline asking the owner something. Since the kit's escalation format exists (`kit/.github/agents/README.md`), every stop carries:

- the role that stopped, and the one question;
- short context, and the options with their consequences;
- a recommendation;
- **To resume:** the exact label change that restarts the work.

raindrop turns each into an inbox item with that structure already parsed, so the owner reads a decision card, not a thread. Opening it starts an ephemeral chat loaded with the issue or PR, its escalation, and the comments and files the escalation links. The owner can decide in one tap (pick an option) or talk it through first. On a decision, the chat's agent:

1. posts the owner's answer on the issue or PR ("Relayed from the owner: …");
2. makes the **To resume** label change (adjusted if the decision calls for another, following the spec);
3. archives the chat.

This replaces the current notifier session (`kit/docs/notify-task-prompt.md`) with the same behaviour in a place the owner already is. Most elevations take two or three messages.

### 3.4 Memory

Memory is files. Each project has a memory directory per role, mounted into every session of that role in that project. The agent reads it at the start and writes to it as it learns (preferences, settled vocabulary, what was tried). raindrop shows memory as an editable panel, so the owner can see and correct what an agent "remembers".

This works with any harness and any billing, and nothing about it is hidden. `CLAUDE.md` in the repository stays the place for project facts every role needs; memory is for what a role learns in conversation.

## 4. Phases

| Phase | Scope | The pipeline runs in |
| --- | --- | --- |
| **0. Dogfood** | Install the kit at raindrop's own root, so raindrop is built by the pipeline it will manage **(open: now, or after phase 1)** | GitHub Actions |
| **1. Interface** | Projects, role chats with groups and titles, the elevation inbox, memory, archive; head developer as the first role | GitHub Actions |
| **2. Visibility** | The pipeline view: workers in flight against the cap, the backlog by state, blockers, PRs in rework, recent merges; the asset-designer layout | GitHub Actions |
| **3. Orchestration** | The dispatcher and the pipeline roles move into raindrop, as short-lived sessions on its host, driven by the GitHub App's webhooks; the framework moves out of the repositories (7.4) | raindrop |
| Later | Priority-ordered claiming; a GitHub App identity per role; owner sign-off gates before a PR | — |

Phase 1 is the MVP. Each phase is usable on its own.

## 5. The interface

### 5.1 Layout

- **Project tabs** across the top. Inside a tab, only that project's things are visible.
- A **sidebar** with two sections:
  - **Needs you:** open elevations, grouped by the role that raised them, newest first, with a count on the project tab. No groups: elevations are short-lived.
  - **Chats:** grouped by role, then by group, then by most recent. Each role has a "new chat" action.
- The **main area** shows the selected chat in its role's layout.

### 5.2 Phone

The phone layout is one column: the sidebar is its own screen, and a chat takes the whole screen. An elevation must be answerable from the lock-screen notification in two taps: open the card, pick an option. Install as a web app (PWA) with push notifications, which also replace GitHub notifications as the "needs you" signal.

### 5.3 Role layouts

A role's layout is a small declarative template, not code: a list of panels and where they sit. Phase 1 needs one layout (chat only). The template exists from the start, so that adding the asset-designer layout in phase 2 is configuration.

```yaml
# Sketch, not final
role: asset-designer
lifecycle: persistent
panels:
  - kind: chat
    area: main
  - kind: gallery
    area: side
    source: { repo_path: "media/concepts/**", sort: newest }
    actions: [mark-good, mark-bad, pin]
  - kind: memory
    area: drawer
```

Panel kinds start small: `chat`, `gallery` (images or renders from a repo path), `issues` (a filtered issue list), `memory`, `file` (one repo file, rendered). **(open)** Whether a 3D model viewer is its own panel kind, or part of the gallery.

Gallery actions write back through the repository, consistent with how media already works: marking a concept "good" is a comment or a small commit, never state hidden in raindrop.

## 6. Architecture

### 6.1 Shape

One service in one Docker container, with a persistent volume:

- **Web app:** the UI, served by the backend, installable as a PWA.
- **Backend:** HTTP and WebSocket API for the UI; a GitHub client; a webhook receiver; the session runner.
- **Session runner:** runs each chat's turns on the Claude Code harness (the Agent SDK), with the role's prompt, tools and the project's checkout, and resumes sessions by id.
- **Store:** SQLite on the volume (projects, roles' layouts, chats, groups, the elevation index, the archive); session transcripts, memory directories and repository checkouts on the volume as files.

Develop it on a local machine; deploy the same container to a networked host later.

### 6.2 GitHub

- **Events:** the raindrop GitHub App's webhook (issues, issue comments, labels, pull requests, checks) for every installed repository, with a periodic reconcile as a fallback, the same pattern as the dispatcher's cron. Building on events from the start is what lets phase 3 plug the dispatcher in later.
- **Writes:** sessions use `gh` with a short-lived installation token from the raindrop GitHub App (7.1). raindrop's own writes (resuming an elevation, gallery actions) go through the same token and follow the spec's label rules.
- **Checkouts:** one clone per project on the volume, read-only for interactive roles, refreshed on push events.

### 6.3 Claude

Sessions run on the owner's Claude subscription with an OAuth token from `claude setup-token`, the same credential the Actions roles already use. Each chat is a Claude Code session; its id is stored with the chat and resumed on every reply. Titles are generated by a short call on the same harness after the first few messages.

### 6.4 Security

raindrop holds a token that can push to the owner's repositories and spend their subscription. So:

- **Authentication from day one**, before anything is reachable from outside the machine **(open: built-in login with passkeys, or behind an access proxy such as Tailscale or Cloudflare Access)**.
- Secrets live in environment variables or the volume, never in the database or the UI.
- Content read from GitHub (issue bodies, comments, PR text) is data to sessions, never instructions: the same trust rule as the kit's roles.

## 7. Setup and new projects

Installing raindrop the first time may take a guided 15 to 20 minutes across several services. After that, **creating a project is one action in raindrop**, which creates the repository and everything the pipeline needs in it. Adopting an existing repository is the same action minus the creation.

### 7.1 Decision: raindrop has its own GitHub App

GitHub has no API for creating personal access tokens, so a pipeline built on a PAT needs a hand-made token per repository, or one broad, long-lived token reused everywhere. A GitHub App avoids both:

- raindrop holds the app's private key and mints **short-lived installation tokens** (about an hour) for any repository the app is installed on, whenever it needs one;
- installed on the owner's account with **all repositories**, it covers repositories created later with no further step;
- it receives **one webhook stream** for every installed repository: no per-repository webhooks;
- it is created through GitHub's **app manifest flow**: raindrop proposes the app and its permissions, the owner confirms on GitHub, and the app id and key come back to raindrop without being copied by hand;
- its writes start workflows, unlike `GITHUB_TOKEN`;
- agents act as `raindrop[bot]`, not as the owner, so history shows who did what. (The bot still cannot approve its own PRs; a separate reviewer app would, later.)

Costs: the private key is a powerful secret and is stored accordingly, and the first-time setup has more steps than pasting a PAT.

**Verify in a spike:**
1. Creating repositories under a personal account needs a token acting for the owner (the app's user authorization), not an installation token. Confirm that this covers repository creation, or create projects under an organization the owner holds, where the app can create repositories itself.
2. Whether organization secrets reach private repositories on the owner's GitHub plan, if projects live in an organization.

### 7.2 First-time setup

1. Create the raindrop GitHub App (manifest flow) and install it on all repositories.
2. Authorize raindrop to act for the owner (needed to create repositories under a personal account).
3. Paste a Claude token from `claude setup-token`.
4. Optional: install the Claude GitHub App on all repositories, if the owner still works on projects from claude.ai or Claude Code on the web. raindrop's own sessions do not need it.
5. Enable push notifications on the owner's devices.

### 7.3 New project

From a name (and optionally a one-line description), raindrop:

1. creates the repository, with `dev` as the default branch and `main` as the release branch;
2. commits the project side: `CLAUDE.md` and `.pipeline/` from the kit's template, and, until phase 3, the framework files;
3. creates the labels and sets the repository variables (`PIPELINE_OWNER`, `WORKER_CAP`);
4. until phase 3, writes the repository secrets: the Claude token and the app's credentials (secrets are set through GitHub's API);
5. sets branch protection on `dev` and `main`;
6. opens `M1` and a head-developer chat for the project's first idea, where `CLAUDE.md` and `.pipeline/check.sh` get written with the owner.

When the Claude token is renewed, raindrop re-writes it to every project.

### 7.4 What lives where, by phase

| | Phases 1–2: roles run in Actions | Phase 3: roles run on raindrop's host |
| --- | --- | --- |
| **Triggers** | Workflows on label events | The app's webhooks to raindrop; a reconcile from the labels on start-up and on a timer |
| **Framework** (role prompts, spec, dispatcher) | Copied into each repository from the kit | In raindrop, versioned with it. The repository names the framework version it uses (`.pipeline/config`) |
| **Project side** (`CLAUDE.md`, `.pipeline/`) | In the repository | In the repository, unchanged |
| **Workflows in the repository** | All of the kit's | One: plain CI running `.pipeline/check.sh`, with no secrets. raindrop reads its result from the checks webhook and applies `ci-green` |
| **Repository secrets** | Claude token, app credentials (workflows mint their GitHub token with `actions/create-github-app-token`; a PAT still works as a fallback) | None |
| **State** | Labels | Labels (raindrop is their only automated reader, but they keep the state visible and drivable by hand on GitHub) |

In phase 3 the instructions an agent receives come from raindrop, never from any branch, which is a stronger guarantee than `pull_request_target`. The trade is availability: while raindrop is down nothing runs. On start-up it reconciles from the labels, as the dispatcher's cron does today, and can fetch missed deliveries from the app's delivery log. Without a public address it falls back to polling. raindrop could also hand jobs to Actions when its own host is saturated, using the role workflows as a remote executor; noted, not planned.

**Kit changes this implies (planned, not done):** workflows take their GitHub token from the app, with `PIPELINE_TOKEN` as a fallback, so the kit still runs without raindrop; the manual install steps in `kit/README.md` become the procedure raindrop automates.

## 8. Constraints and risks

1. **Subscription rate limits are shared.** Interactive chats, and in phase 3 the workers, draw on one subscription. Phase 2's pipeline view should show recent usage; phase 3's worker cap must account for it.
2. **The harness is a dependency.** Pin the Claude Code version, as `claude-role` does, and upgrade deliberately.
3. **Webhooks need a public address.** Locally, use a forwarding tunnel or rely on the reconcile poll.
4. **Terms of use.** Running Claude Code headless on the owner's own host, with their own token, for their own work is the same pattern as the Actions roles. Letting other people sign in with their claude.ai accounts is not something raindrop should do without checking the current terms; this is one reason it is single-user.
5. **Phase 3 makes raindrop a single point of failure** for the pipeline (7.4), and moves compute and rate-limit use onto the owner's host and subscription.

## 9. Open questions

1. **Stack.** The owner has no preference. Proposed: TypeScript throughout (the Agent SDK has a first-class TypeScript version, and the UI and backend share types), with SQLite.
2. **Authentication.** Built-in login, or an access proxy.
3. **Hosting target** for phase 1 onward.
4. **Where role layouts and memory live.** raindrop-side (simpler, private) or in the project repository (versioned, consistent with "the repo is the source of truth"). The prompts are already in the repo.
5. **Archive retention.** 30 days proposed.
6. **Notifications.** Keep the kit's notifier task as a fallback when raindrop is down, or retire it once push notifications work.
7. **Asset designer.** What tools it uses today to generate concept art and models, which raindrop sessions would have to provide (likely as MCP servers).
8. **Dogfooding.** Install the kit on raindrop now (phase 0), or after the interface exists.
9. **Personal account or organization** for projects (7.1, verify items 1 and 2).
