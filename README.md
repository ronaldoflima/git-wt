# git-wt

A minimal `git worktree` helper. Single-file shell function (bash 3.2+ / zsh 5+),
sourced — so `cd` works natively, with no shell-integration shim.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/ronaldoflima/git-wt/main/install.sh | bash
```

The installer clones the repo into `~/.local/share/git-wt`, wires up your shell
rc (`~/.zshrc` or `~/.bashrc`), and runs an **optional interactive setup** that
offers to:

- Pick a preferred IDE from the ones it detects in `$PATH` (saved as `ide` config).
- Override the default `copy_globs` (files copied into new worktrees).

Skip the setup with:

```sh
curl -fsSL https://raw.githubusercontent.com/ronaldoflima/git-wt/main/install.sh | bash -s -- --no-setup
# or
GIT_WT_NO_SETUP=1 curl -fsSL https://raw.githubusercontent.com/ronaldoflima/git-wt/main/install.sh | bash
```

Then open a new terminal (or `source ~/.zshrc` / `source ~/.bashrc`).

## Use

```sh
wt                              # picker → open in configured IDE (fallback cd)
wt <target>                     # shortcut for `wt open <target>`
wt open <target>                # open worktree in IDE (fallback cd)
wt cd <target>                  # cd in terminal (ignores IDE)

wt list                         # git worktree list
wt add <branch>                 # create worktree at ../<repo>+<branch> (creates the branch if missing)
wt add <branch> <path>          # custom path
wt add --no-copy <branch>       # skip .env* copying
wt run <target> <cmd...>        # run command inside worktree without cd
wt rm <target>                  # git worktree remove (blocked if unsafe — see Safe removal)
wt rm --force <target>          # bypass the guardrail (also passes --force to git)
wt rm --merged                  # remove worktrees with merged PRs (requires gh)
wt rm --empty                   # remove worktrees contained in the base branch (local-only)
wt prune                        # git worktree prune

wt help                         # full help
```

`<target>` is a case-insensitive substring matched against the branch name
or the worktree directory basename. Multiple matches open a picker (`fzf`
if available, otherwise a numbered prompt).

## Safe removal

`wt rm` won't delete a worktree that still holds work you haven't backed up.
Before removing, it inspects the worktree and **blocks** (exit 1, nothing
deleted) if any of these hold:

- **Dirty** — modified or untracked files (`git status --porcelain` is non-empty).
- **Detached HEAD** — commits may not be reachable from any branch.
- **No upstream** — the branch was never pushed.
- **Ahead of upstream** — local commits not yet pushed.

It prints the reasons and the exact command to override. `--force` (or `-f`)
skips every check and passes `--force` through to `git worktree remove`, so it
also discards dirty/untracked files — use it only when you mean to.

`wt rm --merged` removes each worktree with `--force`, but first classifies its
files: worktrees with uncommitted changes to **tracked** files, or untracked
files that look like real work, are reported as `pulado: <branch>` and skipped.
Untracked **setup junk** (see below) no longer blocks removal.

> Note: plain `git worktree remove` already refuses dirty/untracked worktrees
> without `--force`. The guardrail adds the unpushed-commits / no-upstream checks
> and reports every reason at once.

## Batch cleanup of contained branches

`wt rm --empty` cleans up worktrees whose branch has **zero commits beyond the
base branch** (`git rev-list --count <base>..HEAD == 0`) — i.e. the tip is
already contained in the base, so nothing is lost by removing it. This catches
ephemeral/agent branches and local branches that never had a PR, which
`--merged` cannot see. It's **100% local** and does not require `gh`.

The base branch is auto-detected (`origin/HEAD`, then `origin/main`, then
`origin/master`). Long-lived branches (`main`, `master`, `develop`, `staging`,
`support/main`, and the base) are never touched.

It prints a classified plan and asks for a single confirmation before deleting:

- **REMOVER** — contained and either clean or carrying only *setup junk*
  (`docker-compose.worktree.yml`, `storage/`, `node_modules/`, `vendor/`, plus
  your `copy_globs` like `.env*`). Removed with `git worktree remove --force`,
  falling back to `rm -rf` + `git worktree prune` on *Directory not empty*.
- **REVISAR** — contained, but with untracked files that look like real work
  (e.g. `ai-docs/`, investigation `*.md`). The files are listed so you can
  decide; answering `y` removes these too.
- **MANTER** — preserved: branches with commits beyond the base, or with
  uncommitted changes to tracked files.

## Configure

Config lives in `~/.config/wt/config` (or `$XDG_CONFIG_HOME/wt/config`).

```sh
wt config ide                   # pick an IDE detected in PATH
wt config ide cursor            # set directly
wt config ide --show            # show current
wt config ide --unset           # remove

wt config copy_globs            # show globs copied on `wt add` (default: .env .env.local .env.testing)
wt config copy_globs ".env .env.local Makefile"
wt config copy_globs --unset
```

Detected IDE candidates: `code`, `cursor`, `code-insiders`, `windsurf`, `zed`,
`subl`, `phpstorm`, `idea`, `webstorm`, `pycharm`, `goland`, `clion`, `rubymine`,
`nvim`, `vim`. Only those present in `$PATH` are offered.

## Optional dependencies

- **fzf** — nicer picker when targets are ambiguous or no args passed.
- **gh** — required for `wt rm --merged` (queries merged PRs via GitHub API).

Without them, `wt` falls back to a numbered prompt / disables the `--merged` flag.

## Why this and not [`git-gtr`](https://github.com/coderabbitai/git-worktree-runner)?

`git-gtr` is more feature-complete (file copy patterns, hooks, AI tool launchers,
Homebrew formula, multi-platform). Use it if you want batteries included.

This project optimizes for a different trade-off:

- **Single file**, ~580 lines, auditable in one sitting.
- **Sourced** — `cd` works without shell integration plugins.
- **Zero non-`git` runtime dependencies** (fzf and gh are optional enhancers).

If those constraints don't matter to you, `git-gtr` is probably the better tool.

## Manual install

```sh
git clone https://github.com/ronaldoflima/git-wt.git ~/.local/share/git-wt
echo '. "$HOME/.local/share/git-wt/wt"' >> ~/.zshrc   # or ~/.bashrc
source ~/.zshrc
```

## Update

```sh
git -C ~/.local/share/git-wt pull
```

## Uninstall

The installer doubles as uninstaller via `--uninstall`. It removes the source
line it added to your rc, and prompts before deleting the install and config
directories.

```sh
# from the cloned repo:
~/.local/share/git-wt/install.sh --uninstall

# or via curl|bash:
curl -fsSL https://raw.githubusercontent.com/ronaldoflima/git-wt/main/install.sh | bash -s -- --uninstall
```

Flags:

- `--yes` — skip all confirmation prompts (non-interactive).
- `--keep-install` — preserve `~/.local/share/git-wt`.
- `--keep-config` — preserve `~/.config/wt`.

Manual fallback (equivalent):

```sh
sed -i.bak '/git-wt\/wt/d' ~/.zshrc        # or ~/.bashrc
rm -rf ~/.local/share/git-wt ~/.config/wt
```

## License

[MIT](LICENSE)
