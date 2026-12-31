# openclaw-sync

> Commit and sync an OpenClaw configuration workspace to a GitHub repository with Git.

[![CI](https://github.com/LceAn/openclaw-sync/actions/workflows/test.yml/badge.svg)](https://github.com/LceAn/openclaw-sync/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Bash 3.2+](https://img.shields.io/badge/bash-3.2%2B-4eaa25.svg)

English · [简体中文](README.zh-CN.md)

`openclaw-sync.sh` is a Bash tool (version 1.0.0, nicknamed 海底龙宫 in its early design notes) that pushes an OpenClaw configuration workspace to a GitHub repository through Git, with an optional pull before each push. It is intended for users who already keep their config directory in its own Git repository and know exactly which GitHub repository it should sync to.

Preflight checks both fetch and push URLs. Resolve merge conflicts first. The workspace needs a single push URL pointing to the configured repository, even in preview mode.

## Preview a workspace offline

```json
{"workspace":"./Config","repo":"example/config","branch":"main"}
```

```bash
bash openclaw-sync.sh --config settings.json --dry-run --push
```

Use a UTF-8 JSON object up to 64 KiB. Unknown or duplicate keys, control characters and empty values produce exit code 2. Set the workspace to the repository root. Sensitive names and partially staged files block automatic staging. The preview describes local files before any pull.

## Features

- `--status` shows working tree status, the last five commits, the `origin` URL (with embedded credentials redacted) and how many commits local and remote are ahead of each other.
- `--dry-run` lists added, modified, deleted, blocked and partially staged paths in the current local tree. Renames count as delete and add. It skips remote probes and logs even with `-fp`.
- `--push` stages all changes (`git add -A`), blocks sensitive filenames, commits with a timestamped message and pushes to `origin`.
- `--pull` performs `git pull --rebase --autostash origin <branch>` before committing; a conflict or failed pull stops the run.
- Preflight verification requires the workspace to be a Git repository on the configured branch whose `origin` is exactly the configured `owner/repo` (HTTPS, SSH or `ssh://` form).
- Sensitive filename guard on staged files: `.env`, `*.env`, `*.pem`, `*.key`, `*.p12`, `*.pfx`, `*.token`, `*.secret`, `id_rsa`, `id_ed25519` and `*credentials*.json` stop the commit; `.env.example` is allowed.
- Never force-pushes, never rewrites history and never deletes remote branches.
- Two helper scripts: an interactive first-sync wizard and an optional repository creator built on the GitHub CLI.

## Prerequisites

- macOS, Linux or WSL, with Bash 3.2+ and Git 2.x.
- The configuration workspace is already a Git repository with the target remote configured as `origin`.
- The workspace has the expected branch checked out, and your Git credentials (SSH agent, Keychain or Credential Manager) can reach `origin`.
- The GitHub CLI `gh`, authenticated with `gh auth login`, is only needed for `init-github-repo.sh`.

Prepare a workspace that is not yet a Git repository:

```bash
cd "$HOME/Desktop/openclaw/Config"
git init -b main
git remote add origin git@github.com:your-account/openclaw-config.git
```

## Quick Start

```bash
git clone https://github.com/LceAn/openclaw-sync.git
cd openclaw-sync
chmod +x openclaw-sync.sh quick-start.sh
./openclaw-sync.sh --version

export OPENCLAW_SYNC_WORKSPACE="$HOME/Desktop/openclaw/Config"
export OPENCLAW_SYNC_REPO="your-account/openclaw-config"
export OPENCLAW_SYNC_BRANCH="main"

./openclaw-sync.sh --status
./openclaw-sync.sh --dry-run --push
./openclaw-sync.sh --push
```

`./quick-start.sh` offers an interactive version of the first run: it checks that Git is installed and the sync script is executable, asks for the workspace path (default `$HOME/Desktop/openclaw/Config`), previews the changes with `-n -p` and then runs `-p`. It does not create the repository or configure `origin`.

## Usage

### Modes

```bash
./openclaw-sync.sh --status                # inspect workspace, commits and divergence
./openclaw-sync.sh --dry-run --push        # preview files that would be synced
./openclaw-sync.sh --push                  # stage, commit and push
./openclaw-sync.sh --pull --push           # pull --rebase --autostash, then commit and push
./openclaw-sync.sh -fp                     # same as --pull --push
```

When `--status` is given, only the status report runs. When `--dry-run` is given (with or without `--push`), only the change preview runs. Otherwise a real sync runs: optional pull, `git add -A`, sensitive filename check, commit, and finally `git push origin <branch>` if `--push` was requested. A run with no changes reports that there is nothing to commit and does not push.

### Options

| Option | Behavior |
| --- | --- |
| `-s`, `--status` | Show workspace, commit and remote divergence information |
| `-n`, `--dry-run` | Preview changes only; no pull, stage, commit or push |
| `-p`, `--push` | Stage, commit and push |
| `-f`, `--pull` | Run `git pull --rebase --autostash` before committing |
| `-fp`, `-pf` | Combined pull and push |
| `-w`, `--workspace PATH` | Use this workspace path for the current run |
| `-v`, `--verbose` | Print debug log lines |
| `-h`, `--help` | Show usage help |
| `-V`, `--version` | Print the version |
| `-c`, `--config FILE` | JSON settings using the Python 3 standard library |

Unknown options exit with code 1; a missing path after `-w` exits with code 2.

### Configuration

| Environment variable | Default | Purpose |
| --- | --- | --- |
| `OPENCLAW_SYNC_WORKSPACE` | `./Config` | Path to the config workspace; relative paths are resolved from the directory you run the script in |
| `OPENCLAW_SYNC_REPO` | `LceAn/openclaw-config` | Target GitHub repository in `owner/repo` form; must match `origin` |
| `OPENCLAW_SYNC_BRANCH` | `main` | Branch to check out, pull and push |

Precedence from highest to lowest is environment, `-w`, JSON, defaults. Relative JSON workspace paths resolve next to the settings file. Use only the keys shown below.

### Safety boundaries

- The tool stops before touching Git if the workspace is missing, is not a Git repository, is on a different branch than configured, or its `origin` does not match `OPENCLAW_SYNC_REPO`. For pull and push it also checks that `origin` is reachable with `git ls-remote`.
- If the pull fails or conflicts, the sync stops and local changes are not committed. Resolve the rebase in the workspace with normal Git commands.
- File names are checked before and after staging. The guard also covers `.env.*` variants and `auth-profiles.json`. Review contents separately. A normal name can still hide a secret.
- When a file is blocked, unstage it with `git restore --staged <path>` and add it to the workspace `.gitignore`. Adding it to `.gitignore` later does not remove it from existing history; rotate the credential first and treat history cleanup as a separate decision.
- No force push, history rewrite or remote branch deletion is performed. `init-github-repo.sh` creates a missing repository with `gh repo create`; if a repository with the same name exists it exits without deleting or recreating it.
- Do not put tokens in scripts, config files or remote URLs. Prefer an SSH agent, macOS Keychain, Git Credential Manager or the system keyring. Status output masks credentials embedded in HTTPS remote URLs as `***`.
- Sync logs are written to `logs/` inside the tool directory and excluded from Git. Treat logs as flow records, not as a place for credentials.

## Project Structure

```
openclaw-sync/
├── openclaw-sync.sh      # main sync CLI (v1.0.0)
├── quick-start.sh        # interactive first-sync wizard
├── init-github-repo.sh   # optional: create the GitHub repository with gh
├── docs/
│   ├── INSTALL.md        # install, authentication and workspace setup (Chinese)
│   └── USAGE.md          # recommended flow, troubleshooting (Chinese)
├── tests/test_sync.sh    # local shell tests
├── PROJECT-PLAN.md       # early product plan
├── TaskBoard/            # early GUI research and design notes
├── CHANGELOG.md
└── ROADMAP.md
```

`PROJECT-PLAN.md` and the files in `TaskBoard/` describe early product ideas such as a desktop GUI and a JSON config file. They are kept for history and do not describe features that exist today.

## Testing

```bash
bash -n openclaw-sync.sh quick-start.sh init-github-repo.sh tests/test_sync.sh
shellcheck -x openclaw-sync.sh quick-start.sh init-github-repo.sh tests/test_sync.sh
bash tests/test_sync.sh
```

`tests/test_sync.sh` uses disposable Git repositories and a command guard to check offline previews, configuration precedence, invalid settings, conflicts, remote matching, sensitive files and partially staged changes.

## Documentation

- [docs/INSTALL.md](docs/INSTALL.md) — installation, authentication and workspace setup (Chinese)
- [docs/USAGE.md](docs/USAGE.md) — recommended flow, multi-device sync, troubleshooting (Chinese)
- [CHANGELOG.md](CHANGELOG.md) — release history
- [ROADMAP.md](ROADMAP.md) — planned changes
- [PROJECT-PLAN.md](PROJECT-PLAN.md) — early product plan (historical)

## License

MIT — see [LICENSE](LICENSE).
