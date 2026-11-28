# Pipeline kit

A project-agnostic development pipeline in which Claude agents turn the owner's ideas into merged code, coordinated entirely through GitHub issues, labels and Actions. The spec is [`docs/process.md`](docs/process.md); read it first.

```
owner ⇄ head developer ─► concept ─► organization ─► plan review ─► arcs
                                                                      │
                      dispatcher (cap) ─► development ─► PR ─► CI ─► review ─► dev
                                                    ▲                   │
                                                    └──── rework ◄──────┘
                 any stop ─► needs-human ─► owner notified ─► owner decides ─► resume
```

## What is in here

The kit is laid out the way it is copied into a project's root.

| Path | What |
| --- | --- |
| `docs/process.md` | The spec. Wins over every other file. |
| `docs/notify-task-prompt.md` | The prompt for the scheduled task that brings escalations to the owner. |
| `.github/agents/` | Role prompts: shared conventions (`README.md`) and one file per role. |
| `.github/actions/claude-role/` | Runs one role: setup, prompt assembly, `claude -p`, transcript upload. |
| `.github/workflows/` | One workflow per role, plus the dispatcher, CI and the notifier. |
| `.github/scripts/` | The dispatcher (`dispatch.sh`) and its unit tests. |
| `tools/create-labels.sh` | Creates the fixed label set in a repository. |
| `template/` | Starting points for the project's side: `CLAUDE.md` and `.pipeline/`. |

## The project contract

A project describes itself in two places only, so the framework never changes to suit one project:

- **`CLAUDE.md`**: what the project is, where its design doc is, its conventions, its media folder.
- **`.pipeline/`**: `check.sh` (required; the headless checks that decide `ci-green`), and optionally `setup/action.yml` (toolchain), `roles/<role>.md` (project notes appended to a role's prompt) and `shared-paths` (exact-path folders for the dispatcher's overlap check).

Details are in `docs/process.md`, "The project contract".

## Installing into a repository

1. Copy `docs/`, `.github/` and `tools/` from this kit into the repository root. Copy `template/CLAUDE.md` and `template/.pipeline/` too, and fill them in. Make `.pipeline/check.sh` run the project's real checks.
2. Create a `dev` branch and make it the default branch. Protect `dev` (PRs only, CI required) and `main` (PRs from `dev`).
3. Create the labels: `tools/create-labels.sh owner/repo`.
4. Add the secrets `CLAUDE_CODE_OAUTH_TOKEN` (from `claude setup-token`) and `PIPELINE_TOKEN` (a token for the owner with issues, pull requests, contents and workflows write; projects too if there is a board).
5. Set the variables: `PIPELINE_OWNER` (the owner's GitHub login), and optionally `WORKER_CAP`, `PIPELINE_REVIEW_INTERVAL`, `PIPELINE_PROJECT_NUMBER`. Set `PIPELINE_PAUSED=true` until the first concept is ready.
6. Optional: create the notification task from `docs/notify-task-prompt.md` and add `HUMAN_NOTIFY_URL` and `HUMAN_NOTIFY_TOKEN`.
7. Open a milestone issue (`M1 · <name>`), set `PIPELINE_PAUSED=false`, and give the head developer its first idea.

Updating a project to a newer kit means copying the framework files over again. A project that has edited a framework file has a fork; carry the change back to the kit instead.

## Where this came from

Distilled from the pipeline that builds Silent Water, a snapshot of which is under [`../reference/silent_water/`](../reference/silent_water/). What changed in the distillation:

- **Project specifics moved out.** Godot, cadkit, the asset process, the design doc's file name, the owner's login and the board number are now project-side (`CLAUDE.md`, `.pipeline/`, repository variables).
- **The look gate is out of the core.** It was asset-specific. A general "owner signs off before the PR" gate is listed under Open items in the spec.
- **(approval) questions are general.** Any concept's breakdown can now stop for the owner before arcs are created, not only asset briefs.
- **Escalations have a fixed shape**, ending in a **To resume** line naming the label change that restarts the work.
- **Audit proposals are `design` issues**, not unlabelled concepts, so they sit with the other future work until the owner and head developer pick them up.
- **The head developer has a role file.**
- **The board is optional**, and the token secret is `PIPELINE_TOKEN` (was `GH_MCP_PAT`).
