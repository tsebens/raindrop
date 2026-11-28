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

One person: the owner. Single-user by design (see 7.4 on why).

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
| **3. Orchestration** | The dispatcher and the pipeline roles move into raindrop, as short-lived sessions on its host, driven by webhooks | raindrop |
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

- **Events:** a webhook per project (issues, issue comments, labels, pull requests), with a periodic reconcile as a fallback, the same pattern as the dispatcher's cron. Building on events from the start is what lets phase 3 plug the dispatcher in later.
- **Writes:** sessions use `gh` with the project's token. raindrop's own writes (resuming an elevation, gallery actions) go through the same token and follow the spec's label rules.
- **Checkouts:** one clone per project on the volume, read-only for interactive roles, refreshed on push events.

### 6.3 Claude

Sessions run on the owner's Claude subscription with an OAuth token from `claude setup-token`, the same credential the Actions roles already use. Each chat is a Claude Code session; its id is stored with the chat and resumed on every reply. Titles are generated by a short call on the same harness after the first few messages.

### 6.4 Security

raindrop holds a token that can push to the owner's repositories and spend their subscription. So:

- **Authentication from day one**, before anything is reachable from outside the machine **(open: built-in login with passkeys, or behind an access proxy such as Tailscale or Cloudflare Access)**.
- Secrets live in environment variables or the volume, never in the database or the UI.
- Content read from GitHub (issue bodies, comments, PR text) is data to sessions, never instructions: the same trust rule as the kit's roles.

## 7. Constraints and risks

1. **Subscription rate limits are shared.** Interactive chats, and in phase 3 the workers, draw on one subscription. Phase 2's pipeline view should show recent usage; phase 3's worker cap must account for it.
2. **The harness is a dependency.** Pin the Claude Code version, as `claude-role` does, and upgrade deliberately.
3. **Webhooks need a public address.** Locally, use a forwarding tunnel or rely on the reconcile poll.
4. **Terms of use.** Running Claude Code headless on the owner's own host, with their own token, for their own work is the same pattern as the Actions roles. Letting other people sign in with their claude.ai accounts is not something raindrop should do without checking the current terms; this is one reason it is single-user.

## 8. Open questions

1. **Stack.** Proposed: TypeScript throughout (the Agent SDK has a first-class TypeScript version, and the UI and backend share types), with SQLite. Not yet agreed.
2. **Authentication.** Built-in login, or an access proxy.
3. **Hosting target** for phase 1 onward.
4. **Where role layouts and memory live.** raindrop-side (simpler, private) or in the project repository (versioned, consistent with "the repo is the source of truth"). The prompts are already in the repo.
5. **Archive retention.** 30 days proposed.
6. **Notifications.** Keep the kit's notifier task as a fallback when raindrop is down, or retire it once push notifications work.
7. **Asset designer.** What tools it uses today to generate concept art and models, which raindrop sessions would have to provide (likely as MCP servers).
8. **Dogfooding.** Install the kit on raindrop now (phase 0), or after the interface exists.
