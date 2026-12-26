Part of the shadowcat-codebase-core skill; read it before adding, splitting or publishing a skill of this family.

# Maintaining this skill family

This family is not fixed — **create a new `shadowcat-codebase-<subsystem>` skill whenever work
opens a subsystem none of the existing skills covers** (e.g. a new milestone like effects,
pathfinding, chat, or audio). Don't stretch an unrelated skill to fit.

When adding one:
1. Follow the fixed shape — Purpose / Key files & seams / Hard invariants / Gotchas / Pointers —
   and keep it orientation+index: point INTO graphify, `docs/design/`, and memory; never duplicate
   them. Cite each invariant's memory slug or design-doc section.
2. Add it to the **Subsystem skills** list in core's SKILL.md, and add its path globs to the activation hook
   (the plugin checkout's `hooks/codebase-skill-reminder.py`, its `SUBSYSTEMS` map). Every hook entry is an
   UNANCHORED substring match, because the Edit/Write payload's `file_path` is always absolute; a
   `^`-anchored pattern is inert while still passing repo-relative test fixtures. Pair each new
   entry with at least one absolute-path assertion in the hook's self-test.
3. This creation step is part of the reviewed skill-update gate (see CLAUDE.md
   `## Codebase Skills & Agents`): a new subsystem with no skill is itself a gate violation.

### Keeping the plugin current

This skill family is the standalone `shadowcat-codebase` plugin repository, checked out at
`~/.claude/skills/shadowcat-codebase/` and addressed as `shadowcat-codebase@skills-dir`. A
`skills-dir` plugin is read live from the checkout: an edit there is visible in the next session,
with no version bump, marketplace refresh or `claude plugin update` step. Shadowcat's own `.claude/`
directory holds repo settings and hooks, not this plugin. Skill edits are committed and pushed from
inside the checkout, whose git history is separate from Shadowcat's. The plugin is disabled by
default and each repo enables it for itself with
`claude plugin enable shadowcat-codebase@skills-dir --scope local`; a consumer updates the skills
by running `git pull` in the checkout.

Consumers also see these skills under a plugin prefix (`shadowcat-codebase:shadowcat-codebase-core`)
rather than the bare id. Take the exact name from the skill listing.
