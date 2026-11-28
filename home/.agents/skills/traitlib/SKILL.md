---
name: traitlib
description: Sync a project's coding traits with Dillon's trait library. Use when a project has `.agents/traitlib.json`, when setting up Traits in a new project, after Traits' `derive_trait` saves or clarifies a trait, before committing changes to `.agents/traits/`, or when asked to share, update, or install traits across projects.
---

# traitlib

`traitlib` installs traits from Dillon's trait library (`~/Code/personal/trait-library`) into a
project's `.agents/traits/`, and sends project changes back. Run it from anywhere inside the project.

## Set up a project

```sh
traitlib list                          # groups: core, typescript, effect, cloudflare-alchemy, …
traitlib init --groups core,typescript,effect [--project <name>] [--exclude a,b]
```

Pick groups by the project's stack: `core` always; `typescript` and `effect` for TypeScript and Effect
code; `cloudflare-alchemy` for Workers deployed with Alchemy. Commit `.agents/traitlib.json`,
`.agents/traitlib.lock.json`, and the installed traits.

## Keep it in sync

- Start of work in a project that has `.agents/traitlib.json`: `traitlib pull`.
- After `derive_trait` saves a trait, run `traitlib status`:
  - `local` (a new trait): ask whether it belongs to every project of a stack or only this one, then
    `traitlib promote <name> --to <group>` or `--to project`. A `core/` trait must not name a
    language, framework, or vendor outside its examples.
  - `changed` (a clarified library trait): `traitlib push <name>`. It is committed to the library and
    pushed, so other projects get it on their next `pull`.
- `conflict` or `differs`: run `traitlib diff <name>`, show Dillon the difference, and ask before
  `traitlib push <name> --force` or `traitlib reset <name>`.
- `behind` or `missing`: `traitlib pull`.

`pull` never overwrites a trait edited in the project; it reports it. `push` refuses to commit over
uncommitted library changes. Report the command's output, and never edit the library checkout by hand
to work around it.
