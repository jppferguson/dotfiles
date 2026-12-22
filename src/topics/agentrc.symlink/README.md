# agentrc

Shared, agent-agnostic AI configuration. This directory is symlinked to `~/.agentrc` by the dotfiles bootstrap, so edits here are live immediately and every tweak is tracked in git.

Anything Claude-specific (settings.json, subagents, statusline) lives in `src/topics/claude/` instead. This directory holds only content any coding agent (Claude Code, Codex, Gemini, OpenCode) can use.

## Layout

- `AGENTS.md` - global instructions for all agents. Each agent loads it via a symlink created by the claude topic's `install.sh`:
  - `~/.claude/CLAUDE.md -> ~/.agentrc/AGENTS.md`
  - `~/.codex/AGENTS.md -> ~/.agentrc/AGENTS.md` (if Codex is installed)
  - `~/.gemini/GEMINI.md -> ~/.agentrc/AGENTS.md` (if Gemini is installed)
  - `~/.config/opencode/AGENTS.md -> ~/.agentrc/AGENTS.md` (if OpenCode is installed)
- `skills/` - global skills, one directory per skill with a `SKILL.md`. Linked into `~/.claude/skills` one skill at a time by the claude topic's `install.sh`, and automatically by its LaunchAgent when a skill is added or removed, never as a whole directory: `~/.claude/skills` must stay a real directory so other tools (gstack, Orca) can add their own skills beside these. Other agents that support the skills format can point at this directory.
  - `next-task` - work the next doto ticket end to end and hand off for review (`--ship` to merge or open a PR per the project's shipping policy)
  - `next` - alias for `next-task`, so `/next` works
  - `refine` - refine raw doto tasks against the code and the Rela brief, with a cross-model review before writing back
  - `audit` - codebase health audit through review lenses (security, data, database, performance, privacy, architecture, testing, tooling, agent tooling), verified and filed in doto; a project's own audit command or `## Audit` section adds its nuances
  - `queue-run` - coordinate parallel Claude and Codex workers through the doto queue, one ship at a time
  - `cloud-run` - launch self-contained doto tasks in Claude Code cloud sessions, review their branches on a Mac, open the PR and retro every run
  - `session-wrap` - end-of-session housekeeping (memory, skill suggestions, stale artifacts)
  - `add-topic` - add a topic for a tool's config or shell setup to the dotfiles repo, declining when nothing is safely trackable
  - `fold-installer-cruft` - fold blocks that CLI installers appended to the shell rc files into the right topic
  - `pre-compact` - check whether now is a safe moment to compact and save the session's working state first
  - `init-agent-context` - set up the AGENT_CONTEXT.md cross-agent pattern in a project
- `references/` - procedures shared by several skills:
  - `rela-gate.md` - Rela snapshots, the drift check before irreversible steps, and writing decisions back
- `scripts/` - helpers the skills call:
  - `agent-capacity.sh` - how many parallel workers the machine's free memory allows
  - `check-codex-review-model.sh` - keep the Codex review profile's model current
  - `doto-attach.sh` - upload an evidence file to a doto task straight from the machine, without putting its bytes in the conversation
  - `cloud-launch.sh` - start a cloud session from a prompt file and print its ID and URL
  - `watch-cloud-branch.sh` - wait for a cloud branch's `cloud: report` commit
  - `check-cloud-diff.mjs` - untrusted-diff gate for a cloud branch (protected paths, secrets, trailers)
- `standards/` - reference standards, read on demand rather than preloaded:
  - `code-style.md`, `markdown-style.md`, `tech-stack.md`, `best-practices.md`, `anti-ai-patterns.md`

## Principles

- **Lean always-on context**: `AGENTS.md` stays small (facts and behavioural rules only). Procedures go in `skills/`, reference material in `standards/`, both loaded on demand.
- **One source of truth**: no per-agent copies of shared content; agents get symlinks or thin shims.
- **Project overrides**: a project's own AGENT_CONTEXT.md / CLAUDE.md wins over these globals.

## History

This started as an Agentrc (based on [AgentOS](https://github.com/buildermethods/agent-os)) setup with a tskr task system. The AgentOS instruction flows and tskr commands were removed in July 2026 (task management moved to doto); see git history if anything needs resurrecting.
