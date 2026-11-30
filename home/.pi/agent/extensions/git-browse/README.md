# git-browse

`/gitbrowse` opens the current repo on its forge (GitHub, GitLab, Bitbucket,
SourceHut, Codeberg/Gitea/Forgejo) in the browser. It's the pi version of
`Snacks.gitbrowse()` (`<leader>og` in Neovim).

## Usage

```text
/gitbrowse                  current branch      …/tree/<branch>
/gitbrowse repo             repo home page      …/owner/repo
/gitbrowse <path>           file or directory   …/blob/<branch>/<path>, …/tree/<branch>/<dir>
/gitbrowse <path>:10-20     file, line range    …/blob/<branch>/<path>#L10-L20
/gitbrowse <revision>       commit              …/commit/<sha>   (sha, HEAD~2, v1.0)
```

Paths are relative to pi's cwd. Tab completes `repo` and tracked paths one
segment at a time.

## Behavior

- **Remote**: the branch's push remote, then its upstream remote, then
  `origin`, then the only remote. If none of those apply, it asks.
- **Refs the remote lacks** (checked against remote-tracking refs from the
  last fetch): with no argument it opens the repo root. Paths fall back to
  the remote's default branch. Commits still open, with a warning that the
  page may 404. A notification lists every fallback it took.
- **Detached HEAD**: links the commit, not `HEAD`.
- **SSH aliases**: dotless SSH hosts (`github-work:o/r`) go through `ssh -G`
  to get the real host name.
- **Unknown hosts** (self-hosted forges whose name doesn't say which forge):
  opens the repo root.
- **Delivery**: `open` (macOS) or `xdg-open` (Linux). Over SSH/mosh, or when
  the opener fails, it copies the URL with pi's `copyToClipboard`, which sends
  OSC 52 to your local terminal.

## Layout

```text
src/
├── index.ts             # registerCommand, completions, notify
├── browse.ts            # resolveBrowseUrl: args + git state → URL (remote/ref fallbacks)
├── browse-args.ts       # parseBrowseArgs (pure)
├── remote-url.ts        # remote URL → https repo URL (pure)
├── browse-url.ts        # forge URL patterns, FORGES table (pure)
├── path-completions.ts  # segment-wise completion (pure)
├── git.ts               # every git/ssh process; Run is injectable
└── deliver-url.ts       # open vs. copy
```

To add a forge, add an entry to `FORGES` in `browse-url.ts` and a case to
`browse-url.test.ts`.

```bash
npm run check --workspace=pi-git-browse-extension   # from home/.pi
```
