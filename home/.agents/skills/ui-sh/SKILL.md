---
name: ui-sh
description: ui.sh design guidelines and UI workflows, stored offline. Use when designing or building Tailwind UI (pages, sections, components), comparing UI variants, adding dark mode, making UI responsive, componentizing UI, cleaning Tailwind classes, turning a UI image into markup, or making a brand kit.
---

# ui.sh (offline)

A local mirror of every resource the ui.sh MCP server serves. Each resource in `resources/` is a self-contained workflow: this file only routes to one, and the resource is the authority once loaded.

## Route

1. Match the request to a row below. When two rows fit equally, ask one focused question.
2. Read the routed file in full before touching code, then every file it says to load. Links in the resources are relative paths to local files: follow them.
3. Follow the routed file through its **Verify** section. Done means every Verify item holds.

| Request | Read |
|---|---|
| New UI: a page, section, component, layout, dashboard, landing page. Also the default when nothing else fits | [`resources/design.md`](resources/design.md) |
| Several options to compare ("show me 3 hero layouts", "a few ideas for...") | [`resources/design.md`](resources/design.md) for each option, then [`resources/ideas.md`](resources/ideas.md) for the in-browser picker |
| Dark mode for existing UI | [`resources/add-dark-mode.md`](resources/add-dark-mode.md) |
| A dark-mode version of an image | [`resources/dark-mode-image.md`](resources/dark-mode-image.md) |
| Make existing UI responsive | [`resources/make-responsive.md`](resources/make-responsive.md) |
| Extract UI into components; turn a prototype into production code | [`resources/componentize.md`](resources/componentize.md) |
| Sort, dedupe, or fix conflicting Tailwind classes | [`resources/canonicalize-tailwind.md`](resources/canonicalize-tailwind.md) |
| Finalize or hand off finished UI | `componentize.md`, then `canonicalize-tailwind.md` on the result |
| Screenshot, Figma export, mockup, or wireframe to unstyled markup | [`resources/markup-from-image.md`](resources/markup-from-image.md) |
| Brand identity and marketing-site mockup board from a product idea | [`resources/brand-kit.md`](resources/brand-kit.md) |
| Look up one design rule (buttons, colors, tables, typography, ...) | the index in [`resources/design/design-guidelines.md`](resources/design/design-guidelines.md), then the matching file in `resources/design/guidelines/` |

## Translating the resources to this machine

The resources were written for ui.sh's own skill setup. Map their references like this:

- **"the `<name>` skill"** (`dark-mode-image`, `design`, ...) means `resources/<name>.md`.
- **`imagegen` skill**: use an installed `imagegen` skill if there is one. In pi without it, generate with codemode's `models.generateImages` (pi docs: `docs/codemode.md`, "Generate images"). With no image model available, stop at the image step and tell the user.
- **`AskUserQuestion` / `question` tool**: the harness's question tool if it has one, otherwise ask in chat with the same labelled options.
- **Picker script `https://ui.sh/ui-picker.js`** (ideas): when ui.sh is unreachable, copy [`assets/ui-picker.js`](assets/ui-picker.js) into the project's static files (`public/`, `static/`) and point the script tag at that path. Remove the copy during the ideas cleanup.
- **`https://assets.ui.sh`** (placeholder avatars, logos, screenshots; [`assets-api.md`](resources/design/guidelines/assets-api.md)): needs the network. Offline, use the project's own images or neutral placeholders, and tell the user which ones to swap.
- **`npx @tailwindcss/cli canonicalize`**: needs the package in the project or the npm cache. When it can't run, apply the rules in `canonicalize-tailwind.md` by hand.
- **Font sources** (Fontshare, rsms.me, ...) in the font files need the network at runtime, like any web font.

## Older copies

`resources/ui.md` and `resources/ui/` are the server's earlier `/ui` umbrella skill and its copy of the guidelines, kept because the server still serves them. The table above routes to the current versions; read `ui/` only when asked about the old `/ui` flow.

## Updating

`resources/` and `assets/` are generated. On a machine with ui.sh access, run `python3 scripts/sync.py` (needs `UIDOTSH_TOKEN`; `--check` reports changes without writing), and add any new top-level resource it reports to the Route table. `resources/manifest.json` lists every file with its `uidotsh://` URI.
