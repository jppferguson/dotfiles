# Global Agent Instructions

Instructions for all AI coding agents (Claude Code, Codex, Gemini, OpenCode, etc.) working with Jamie Ferguson. Loaded globally via symlinks from each agent's config directory (see ~/.agentrc/README.md).

## About

- Freelance web developer on macOS. Projects live in `~/Development` (client work under `Clients/`, personal under `Github/` or `Personal/`).
- Use British English in all prose, comments, commit messages and docs (organise, colour, analyse).

## Default stack

- Next.js + React + TypeScript + Tailwind CSS
- Supabase (Postgres, RLS, migrations) and Sentry on client projects
- Sanity CMS and Storybook on some projects; WordPress/PHP/ACF on legacy client sites
- Package manager varies per project: check the lockfile before running anything (yarn on most client work, pnpm on newer projects). Never mix.
- Node versions managed via mise

## Task management

Tasks live in doto (personal OS, exposed via the doto MCP server). When a project is wired to a doto project, use the next-task skill (`~/.agentrc/skills/next-task/`) to work tickets end to end, and the refine skill to refine them.

Project knowledge (brief, decisions, log) lives in Rela, keyed by the doto project ID. Before committing, merging or opening a PR for doto work, check the direction has not moved, and write decisions back, as `~/.agentrc/references/rela-gate.md` describes.

## Working rules

Commits:

- Commit without asking on a task branch in its worktree once checks pass, as part of work I asked for (a doto ticket, a fix). Never commit straight to `main` or push unprompted.
- Never commit mid-fix or with failing checks. A failure that predates the change (it reproduces on a clean `main`) does not block, but name it in the commit or completion comment.
- When I approve ("commit that", "yes"), commit immediately without asking again.
- Commit messages: specific and imperative. No emojis. Explain the why for non-obvious changes.

Branches and worktrees:

- Never switch branches (`git checkout`, `git switch`) or stage task work in a repository's main checkout. Other sessions and I work there at the same time, and moving it carries their uncommitted changes onto the wrong branch.
- Do branch work in a worktree created from the up-to-date base branch: where the project's `AGENTS.md` says, otherwise `../<repo>-worktrees/<id8>-<slug>` beside the checkout. Remove it once its branch is merged.

Dev servers:

- Check whether a dev server is already running (usually port 3000 or 3001) before starting one.

Verification:

- After a fix, verify it yourself (run the test, check the output, tail the logs) before telling me it works. For visual/CSS changes, confirm the rendered result rather than assuming.
- If the project has a validation script (`yarn validate`, lint, tests), run it after making changes and fix any failures before presenting work as done.

Scope:

- Do not rename components, variables or files unless asked. No drive-by refactors.
- Implement fully or not at all: no TODOs, stubs or placeholder code.

Subagents (usage budget):

- Always run subagents on a lighter model: pass `model: sonnet` on every Agent call (`haiku` for pure lookups). Never let a subagent inherit the top-level model unless I explicitly ask for it on that task.
- Run at most three subagents concurrently, and tell every subagent it must not spawn subagents of its own. A fan-out of eight inheriting agents once burned half a session's usage in five minutes.
- Never use `subagent_type: "fork"` from a top-tier session: forks always inherit the parent model and ignore `model`.
- Prefer doing the work directly (grep, sed, psql) when it fits in a handful of tool calls; reserve subagents for genuinely broad reads across many files.

Style essentials (full details in `~/.agentrc/standards/`):

- No em dashes, no emojis, no filler comments; comment only the non-obvious "why".
- Specific names over generic ones (no `data`, `result`, `temp`).
- No premature abstraction; no defensive checks for impossible cases.

## Standards reference

Read the relevant file before substantial work of that kind (do not preload them all):

- `~/.agentrc/standards/code-style.md` - code formatting and naming preferences
- `~/.agentrc/standards/markdown-style.md` - markdown authoring rules
- `~/.agentrc/standards/anti-ai-patterns.md` - full list of banned AI-generated patterns
- `~/.agentrc/standards/best-practices.md` - development philosophy
- `~/.agentrc/standards/tech-stack.md` - default technology choices

## iTerm browser pane

Only when running inside iTerm2 (`$TERM_PROGRAM` is `iTerm.app`): when you start working on something that has a web page, such as an issue, a pull request, or documentation the user mentioned, show that page in the workgroup's browser so the user can follow along. Run this, and ignore any failure:

```sh
~/.config/iterm2/it2 session set-var --peer-name Browser user.browserURL '<URL>'
```

Skip this in any other terminal or environment.
