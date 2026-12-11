# CLAUDE.md

<!-- AGENT_CONTEXT: ./AGENT_CONTEXT.md -->

This file provides Claude-specific guidance when working with this repository.
General project context and shared guidelines are in AGENT_CONTEXT.md.

## Claude-Specific Instructions

## gstack

Never use `mcp__claude-in-chrome__*` tools.

gstack skills registered under `~/.claude/skills` on the MacBook Pro: `/office-hours`, `/plan-ceo-review`, `/plan-eng-review`, `/review`, `/qa`, `/autoplan`, `/careful`, `/freeze`, `/unfreeze`, `/gstack-upgrade` and `/gstack-ship` (use this one, not `/ship`). The rest of the gstack pack (`/browse`, `/investigate`, `/cso` and others) is optional and only invocable on a machine where it has been installed: check `ls ~/.claude/skills` before relying on a skill, and do not assume the `/gstack` router reaches an uninstalled one.
