# openclaw-sync

> 用 Git 把 OpenClaw 配置工作区提交并同步到 GitHub 仓库。

[![CI](https://github.com/LceAn/openclaw-sync/actions/workflows/test.yml/badge.svg)](https://github.com/LceAn/openclaw-sync/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Bash 3.2+](https://img.shields.io/badge/bash-3.2%2B-4eaa25.svg)

[English](README.md) · 简体中文

`openclaw-sync.sh` 是一个 Bash 工具（版本 1.0.0，早期设计文档中称“海底龙宫”），通过 Git 把 OpenClaw 配置工作区推送到 GitHub 仓库，并可在推送前先拉取远端更新。它适合已经把配置目录初始化为独立 Git 仓库、并且明确知道要同步到哪个 GitHub 仓库的用户。

预检同时核对拉取和推送地址。请先处理未解决的索引冲突。即使在预览模式下，工作区也只能有一个推送地址，并且须指向配置的仓库。

## 离线预览工作区

```json
{"workspace":"./Config","repo":"example/config","branch":"main"}
```

```bash
bash openclaw-sync.sh --config settings.json --dry-run --push
```

使用不超过 64 KiB 的 UTF-8 JSON 对象。未知字段、重复字段、控制字符和空值返回退出码 2。工作区必须指向仓库根目录。敏感文件名和部分暂存会阻止自动暂存。预览只反映拉取前的本地文件。

## 功能特性

- `--status` 显示工作区状态、最近五次提交、`origin` 地址（内嵌凭据会被遮盖），以及本地与远端互相领先的提交数。
- `--dry-run` 核对本地新增、修改、删除、被拦截及部分暂存的路径数。重命名按删除与新增各一次统计。与 `-fp` 组合时也跳过远端探测和日志写入。
- `--push` 暂存全部变更（`git add -A`），拦截敏感文件名，使用带时间戳的信息提交并推送到 `origin`。
- `--pull` 在提交前执行 `git pull --rebase --autostash origin <branch>`；拉取失败或出现冲突时停止同步。
- 前置检查要求工作区是 Git 仓库、当前分支与配置一致，并且 `origin` 精确匹配配置的 `owner/repo`（支持 HTTPS、SSH 及 `ssh://` 形式）。
- 暂存后的敏感文件名防护：`.env`、`*.env`、`*.pem`、`*.key`、`*.p12`、`*.pfx`、`*.token`、`*.secret`、`id_rsa`、`id_ed25519` 和 `*credentials*.json` 会阻止提交；`.env.example` 允许提交。
- 不执行强制推送、不改写历史、不删除远端分支。
- 附带两个辅助脚本：交互式首次同步向导，以及基于 GitHub CLI 的可选仓库创建脚本。

## 使用前提

- macOS、Linux 或 WSL，具备 Bash 3.2+ 与 Git 2.x。
- 配置工作区本身已经是 Git 仓库，并已将目标远端配置为 `origin`。
- 工作区已切到预期分支，且当前 Git 凭据（SSH Agent、Keychain 或 Credential Manager）能够访问 `origin`。
- 只有 `init-github-repo.sh` 需要 GitHub CLI `gh` 并已通过 `gh auth login` 登录。

如果工作区还不是 Git 仓库，先执行：

```bash
cd "$HOME/Desktop/openclaw/Config"
git init -b main
git remote add origin git@github.com:your-account/openclaw-config.git
```

## 快速开始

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

`./quick-start.sh` 是首次同步的交互式版本：检查 Git 是否安装、同步脚本是否可执行，询问工作区路径（默认 `$HOME/Desktop/openclaw/Config`），先用 `-n -p` 预览变更，再执行 `-p`。它不会创建远端仓库，也不会配置 `origin`。

## 使用

### 运行模式

```bash
./openclaw-sync.sh --status                # 查看工作区、提交与远端差异
./openclaw-sync.sh --dry-run --push        # 预览将要同步的文件
./openclaw-sync.sh --push                  # 暂存、提交并推送
./openclaw-sync.sh --pull --push           # 先 pull --rebase --autostash，再提交并推送
./openclaw-sync.sh -fp                     # 等同于 --pull --push
```

指定 `--status` 时只输出状态报告；指定 `--dry-run`（无论是否同时带 `--push`）时只输出变更预览。否则执行真正的同步：可选的拉取、`git add -A`、敏感文件名检查、提交，以及在指定 `--push` 时执行 `git push origin <branch>`。没有任何变更时，脚本提示无需提交后即结束，不会推送。

### 参数

| 参数 | 行为 |
| --- | --- |
| `-s`, `--status` | 显示工作区、提交和远端差异信息 |
| `-n`, `--dry-run` | 只预览变更，不拉取、暂存、提交或推送 |
| `-p`, `--push` | 暂存、提交并推送 |
| `-f`, `--pull` | 提交前执行 `git pull --rebase --autostash` |
| `-fp`, `-pf` | 同时拉取并推送 |
| `-w`, `--workspace PATH` | 本次运行指定的工作区路径 |
| `-v`, `--verbose` | 输出调试日志 |
| `-h`, `--help` | 显示帮助 |
| `-V`, `--version` | 显示版本号 |
| `-c`, `--config FILE` | 使用 Python 3 标准库读取 JSON 配置 |

未知参数以退出码 1 结束；`-w` 后面缺少路径时以退出码 2 结束。

### 配置

| 环境变量 | 默认值 | 用途 |
| --- | --- | --- |
| `OPENCLAW_SYNC_WORKSPACE` | `./Config` | 配置工作区路径；相对路径相对于运行脚本时所在的目录 |
| `OPENCLAW_SYNC_REPO` | `LceAn/openclaw-config` | 目标 GitHub 仓库，格式为 `owner/repo`，必须与 `origin` 一致 |
| `OPENCLAW_SYNC_BRANCH` | `main` | 用于检查、拉取和推送的分支 |

按环境变量、`-w`、JSON、默认值的顺序取值。JSON 工作区的相对路径以配置文件所在目录为基准。只接受下方示例中的字段。

### 安全边界

- 工作区不存在、不是 Git 仓库、当前分支与配置不一致，或 `origin` 与 `OPENCLAW_SYNC_REPO` 不匹配时，工具会在操作 Git 之前停止。拉取和推送前还会通过 `git ls-remote` 确认 `origin` 可访问。
- 拉取失败或发生冲突时同步立即停止，不会继续提交本地内容。请在工作区中用常规 Git 命令处理 rebase。
- 暂存前后都核查敏感文件名，包括 `.env.*` 变体和 `auth-profiles.json`。文件名检查无法发现普通文件内的密钥，请同时核对文件内容。
- 文件被拦截后，用 `git restore --staged <path>` 将其移出暂存区，并补充到工作区的 `.gitignore`。事后才加入 `.gitignore` 并不会清除已有提交中的内容；应先轮换凭据，再单独评估历史清理。
- 工具不执行强制推送、历史重写或远端分支删除。`init-github-repo.sh` 使用 `gh repo create` 创建不存在的仓库；若同名仓库已存在，则直接退出，不删除也不重建。
- 不要把 Token 写进脚本、配置文件或远端 URL，优先使用 SSH Agent、macOS Keychain、Git Credential Manager 或系统密钥环。状态输出会把 HTTPS 远端 URL 中内嵌的凭据遮盖为 `***`。
- 同步日志写在工具目录下的 `logs/` 中，已被 Git 忽略。日志只用于记录流程，不应存放凭据。

## 项目结构

```
openclaw-sync/
├── openclaw-sync.sh      # 主同步脚本（v1.0.0）
├── quick-start.sh        # 交互式首次同步向导
├── init-github-repo.sh   # 可选：用 gh 创建 GitHub 仓库
├── docs/
│   ├── INSTALL.md        # 安装、认证与工作区配置
│   └── USAGE.md          # 推荐流程与故障处理
├── tests/test_sync.sh    # 本地 Shell 测试
├── PROJECT-PLAN.md       # 早期项目规划
├── TaskBoard/            # 早期 GUI 调研与设计笔记
├── CHANGELOG.md
└── ROADMAP.md
```

`PROJECT-PLAN.md` 和 `TaskBoard/` 中的文件记录的是桌面 GUI、JSON 配置文件等早期产品设想，仅作历史保留，不代表当前已实现的功能。

## 测试

```bash
bash -n openclaw-sync.sh quick-start.sh init-github-repo.sh tests/test_sync.sh
shellcheck -x openclaw-sync.sh quick-start.sh init-github-repo.sh tests/test_sync.sh
bash tests/test_sync.sh
```

`tests/test_sync.sh` 通过临时仓库和命令拦截验证离线预览、配置优先级、非法字段、冲突、远端匹配、敏感文件和部分暂存。

## 文档

- [docs/INSTALL.md](docs/INSTALL.md) — 安装、认证与工作区配置
- [docs/USAGE.md](docs/USAGE.md) — 推荐流程、多设备同步与故障处理
- [CHANGELOG.md](CHANGELOG.md) — 更新日志
- [ROADMAP.md](ROADMAP.md) — 未来更新计划
- [PROJECT-PLAN.md](PROJECT-PLAN.md) — 早期项目规划（历史文档）

## 许可证

MIT，详见 [LICENSE](LICENSE)。
