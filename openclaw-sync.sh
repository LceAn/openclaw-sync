#!/bin/bash
# =============================================================================
# 海底龙宫 (openclaw-sync) - OpenClaw 配置同步工具
# =============================================================================
# 版本：1.0.0
# 作者：LceAn
# 许可：MIT
# 仓库：https://github.com/LceAn/openclaw-sync
#
# 功能：
#   智能同步 OpenClaw 工作区配置到 GitHub 仓库
#
# 用法：
#   ./openclaw-sync.sh [选项]
#
# 选项：
#   -p, --push        推送到 GitHub
#   -f, --pull        先从远程拉取更新
#   -n, --dry-run     预览模式
#   -s, --status      仅显示状态
#   -v, --verbose     详细输出
#   -w, --workspace   指定工作区路径
#   -h, --help        显示帮助
#
# 示例：
#   ./openclaw-sync.sh -p              # 提交并推送
#   ./openclaw-sync.sh -fp             # 拉取 + 提交 + 推送
#   ./openclaw-sync.sh -n -p           # 预览推送
#   ./openclaw-sync.sh -w ~/my-config  # 指定工作区
# =============================================================================

set -euo pipefail

# =============================================================================
# 版本信息
# =============================================================================
readonly VERSION="1.0.0"
readonly REPO_URL="https://github.com/LceAn/openclaw-sync"

# =============================================================================
# 默认配置
# =============================================================================
DEFAULT_GITHUB_REPO="LceAn/openclaw-config"
DEFAULT_GITHUB_BRANCH="main"
DEFAULT_WORKSPACE="./Config"
CONFIG_FILE=""

# =============================================================================
# 全局变量
# =============================================================================
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_DIR=""
GITHUB_REPO=""
GITHUB_BRANCH=""

# 标志位
DO_PUSH=false
DO_PULL=false
DRY_RUN=false
STATUS_ONLY=false
VERBOSE=false

# 日志文件
LOG_DIR=""
LOG_FILE=""

# =============================================================================
# 颜色定义
# =============================================================================
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    CYAN='\033[0;36m'
    MAGENTA='\033[0;35m'
    BOLD='\033[1m'
    NC='\033[0m'
else
    RED=''
    GREEN=''
    YELLOW=''
    BLUE=''
    CYAN=''
    MAGENTA=''
    BOLD=''
    NC=''
fi

# =============================================================================
# 日志函数
# =============================================================================

log() {
    local level="$1"
    local color="$2"
    shift 2
    local message="$*"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    # 输出到终端
    echo -e "[$timestamp] [${color}${level}${NC}] $message"
    
    # 输出到日志文件
    if [[ -n "$LOG_FILE" ]]; then
        echo "[$timestamp] [$level] $message" >> "$LOG_FILE"
    fi
}

info() { log "INFO" "$CYAN" "$@"; }
success() { log "SUCCESS" "$GREEN" "$@"; }
warn() { log "WARN" "$YELLOW" "$@"; }
error() { log "ERROR" "$RED" "$@"; }
debug() {
    if [[ "$VERBOSE" == true ]]; then
        log "DEBUG" "$MAGENTA" "$@"
    fi
}

print_header() {
    local text="$1"
    local width=50
    local line
    printf -v line '%*s' "$width" ''
    line=${line// /=}
    
    echo -e "${CYAN}${line}${NC}"
    echo -e "${CYAN}${BOLD}$text${NC}"
    echo -e "${CYAN}${line}${NC}"
}

print_banner() {
    echo -e "${CYAN}"
    echo "╔══════════════════════════════════════════════╗"
    echo "║                                              ║"
    echo "║          🐉  海底龙宫 (openclaw-sync)        ║"
    echo "║                                              ║"
    echo "║              OpenClaw 同步工具 v${VERSION}           ║"
    echo "║                                              ║"
    echo "╚══════════════════════════════════════════════╝"
    echo -e "${NC}"
}

# =============================================================================
# 工具函数
# =============================================================================

cleanup() {
    debug "清理临时资源..."
    # 可以在这里添加清理逻辑
}

init_log() {
    local workspace_name
    workspace_name=$(basename "$WORKSPACE_DIR")
    LOG_DIR="$SCRIPT_DIR/logs"
    mkdir -p "$LOG_DIR"
    LOG_FILE="$LOG_DIR/sync-${workspace_name}-$(date +%Y%m%d_%H%M%S).log"
    touch "$LOG_FILE"
    debug "日志文件：$LOG_FILE"
}

# =============================================================================
# 配置加载
# =============================================================================

read_settings() {
    command -v python3 >/dev/null || { error "--config 需要 Python 3" >&2; return 2; }
    python3 - "$1" <<'PY'
import json
import os
import sys


def distinct(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError()
        result[key] = value
    return result


try:
    path = os.path.abspath(sys.argv[1])
    if not os.path.isfile(path) or os.path.getsize(path) > 65536:
        raise ValueError()
    with open(path, encoding="utf-8-sig") as source:
        data = json.load(source, object_pairs_hook=distinct)
    keys = ("workspace", "repo", "branch")
    if not isinstance(data, dict) or not data or set(data) - set(keys):
        raise ValueError()
    if not all(isinstance(v, str) and v.strip() and v.isprintable() for v in data.values()):
        raise ValueError()
    if "workspace" in data:
        data["workspace"] = os.path.abspath(os.path.join(os.path.dirname(path), data["workspace"]))
        if not data["workspace"].isprintable():
            raise ValueError()
    for key in keys:
        print(data.get(key, ""))
    print("end")
except (ValueError, OSError, RecursionError):
    print("Invalid JSON settings: use workspace, repo and/or branch only", file=sys.stderr)
    sys.exit(2)
PY
}

load_config() {
    if [[ -n "$CONFIG_FILE" ]]; then
        local values workspace repo branch
        values=$(read_settings "$CONFIG_FILE") || return 2
        {
            IFS= read -r workspace
            IFS= read -r repo
            IFS= read -r branch
        } <<< "$values"
        WORKSPACE_DIR="${WORKSPACE_DIR:-$workspace}"
        GITHUB_REPO="${GITHUB_REPO:-$repo}"
        GITHUB_BRANCH="${GITHUB_BRANCH:-$branch}"
    fi
    debug "加载配置..."
    
    # 默认配置
    WORKSPACE_DIR="${WORKSPACE_DIR:-$DEFAULT_WORKSPACE}"
    GITHUB_REPO="${GITHUB_REPO:-$DEFAULT_GITHUB_REPO}"
    GITHUB_BRANCH="${GITHUB_BRANCH:-$DEFAULT_GITHUB_BRANCH}"
    # 从环境变量加载（优先级最高）
    WORKSPACE_DIR="${OPENCLAW_SYNC_WORKSPACE:-$WORKSPACE_DIR}"
    GITHUB_REPO="${OPENCLAW_SYNC_REPO:-$GITHUB_REPO}"
    GITHUB_BRANCH="${OPENCLAW_SYNC_BRANCH:-$GITHUB_BRANCH}"
    
    debug "工作区：$WORKSPACE_DIR"
    debug "GitHub 仓库：$GITHUB_REPO"
    debug "分支：$GITHUB_BRANCH"
}

# =============================================================================
# 参数解析
# =============================================================================

parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -p|--push)
                DO_PUSH=true
                shift
                ;;
            -f|--pull)
                DO_PULL=true
                shift
                ;;
            -n|--dry-run)
                DRY_RUN=true
                shift
                ;;
            -s|--status)
                STATUS_ONLY=true
                shift
                ;;
            -v|--verbose)
                VERBOSE=true
                shift
                ;;
            -c|--config)
                if [[ $# -lt 2 || -z "${2:-}" || -n "$CONFIG_FILE" ]]; then
                    error "--config 需要且只接受一个文件路径"
                    exit 2
                fi
                CONFIG_FILE="$2"
                shift 2
                ;;
            -w|--workspace)
                if [[ $# -lt 2 ]]; then
                    error "$1 需要工作区路径"
                    exit 2
                fi
                WORKSPACE_DIR="$2"
                shift 2
                ;;
            -h|--help)
                show_help
                exit 0
                ;;
            -fp|-pf)
                DO_PULL=true
                DO_PUSH=true
                shift
                ;;
            -V|--version)
                echo "海底龙宫 (openclaw-sync) v$VERSION"
                exit 0
                ;;
            *)
                error "未知参数：$1"
                echo "使用 -h 或 --help 查看帮助"
                exit 1
                ;;
        esac
    done
}

show_help() {
    cat << EOF
${BOLD}海底龙宫 (openclaw-sync) v${VERSION}${NC}

${BOLD}用法:${NC}
  $0 [选项]

${BOLD}选项:${NC}
  -p, --push        推送到 GitHub 仓库
  -f, --pull        先从远程拉取更新（双向同步）
  -n, --dry-run     预览模式，不执行实际操作
  -s, --status      仅显示同步状态
  -v, --verbose     详细输出模式
  -w, --workspace   指定工作区路径
  -c, --config FILE 读取 JSON（workspace、repo、branch）
  -h, --help        显示此帮助信息
  -V, --version     显示版本号

${BOLD}示例:${NC}
  $0 -p                         # 提交并推送
  $0 -fp                        # 拉取 + 提交 + 推送
  $0 -n -p                      # 预览推送操作
  $0 -w ~/my-config -p          # 指定工作区并推送

${BOLD}环境变量:${NC}
  OPENCLAW_SYNC_WORKSPACE       工作区路径
  OPENCLAW_SYNC_REPO            GitHub 仓库（格式：user/repo）
  OPENCLAW_SYNC_BRANCH          分支名称（默认：main）

${BOLD}仓库:${NC}
  $REPO_URL

EOF
}

# =============================================================================
# 前置检查
# =============================================================================

check_prerequisites() {
    print_header "前置检查"
    
    local has_error=false
    
    # 检查 Git
    if ! command -v git &> /dev/null; then
        error "Git 未安装，请先安装 Git"
        has_error=true
    else
        success "Git 已安装：$(git --version)"
    fi
    
    if [[ ! "$GITHUB_REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
        error "仓库格式无效，应为 owner/repository：$GITHUB_REPO"
        has_error=true
    fi

    if ! git check-ref-format --branch "$GITHUB_BRANCH" &> /dev/null; then
        error "分支名称无效：$GITHUB_BRANCH"
        has_error=true
    fi

    # 检查工作区目录
    if [[ ! -d "$WORKSPACE_DIR" ]]; then
        error "工作区目录不存在：$WORKSPACE_DIR"
        has_error=true
    else
        WORKSPACE_DIR=$(cd -- "$WORKSPACE_DIR" && pwd -P)
        success "工作区目录存在：$WORKSPACE_DIR"
    fi

    if [[ -d "$WORKSPACE_DIR" ]] && ! git -C "$WORKSPACE_DIR" rev-parse --is-inside-work-tree &> /dev/null; then
        error "工作区不是 Git 仓库：$WORKSPACE_DIR"
        has_error=true
    elif [[ -d "$WORKSPACE_DIR" ]]; then
        local top
        top=$(git -C "$WORKSPACE_DIR" rev-parse --show-toplevel 2>/dev/null || true)
        if [[ "$top" != "$WORKSPACE_DIR" ]]; then
            error "请指向仓库根目录，避免暂存子目录之外的变更"
            has_error=true
        fi
        local current_branch
        current_branch=$(git -C "$WORKSPACE_DIR" branch --show-current)
        if [[ "$current_branch" != "$GITHUB_BRANCH" ]]; then
            error "当前分支为 $current_branch，预期分支为 $GITHUB_BRANCH"
            has_error=true
        fi

        local remote_url push_urls unmerged
        if ! unmerged=$(git -C "$WORKSPACE_DIR" ls-files --unmerged) || [[ -n "$unmerged" ]]; then
            error "索引存在未解决的冲突，或无法读取索引"
            has_error=true
        fi
        remote_url=$(git -C "$WORKSPACE_DIR" remote get-url origin 2>/dev/null || true)
        push_urls=$(git -C "$WORKSPACE_DIR" remote get-url --push --all origin 2>/dev/null || true)
        if ! remote_matches_repo "$remote_url" "$GITHUB_REPO"; then
            error "origin 与目标仓库不一致，拒绝继续"
            has_error=true
        elif ! remote_matches_repo "$push_urls" "$GITHUB_REPO"; then
            error "origin 必须只有一个推送地址，且与目标仓库一致"
            has_error=true
        elif [[ "$has_error" == true ]]; then
            error "请先解决本地工作区问题"
        elif [[ "$DRY_RUN" == false && "$STATUS_ONLY" == false && ( "$DO_PULL" == true || "$DO_PUSH" == true ) ]] && ! git -C "$WORKSPACE_DIR" ls-remote origin &> /dev/null; then
            error "无法通过 origin 访问目标仓库：$GITHUB_REPO"
            has_error=true
        else
            success "目标仓库已核对：$GITHUB_REPO"
        fi
    fi
    
    if [[ "$has_error" == true ]]; then
        error "前置检查失败"
        exit 1
    fi
}

remote_matches_repo() {
    local remote_url="${1:-}"
    local expected_repo="${2:-}"
    case "$remote_url" in
        "https://github.com/$expected_repo"|"https://github.com/$expected_repo.git"|\
        "git@github.com:$expected_repo"|"git@github.com:$expected_repo.git"|\
        "ssh://git@github.com/$expected_repo"|"ssh://git@github.com/$expected_repo.git")
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

redact_remote_url() {
    local remote_url="${1:-}"
    if [[ "$remote_url" == *"://"*"@"* ]]; then
        printf '%s\n' "$remote_url" | sed -E 's#(://)[^/@]+@#\1***@#'
    else
        printf '%s\n' "$remote_url"
    fi
}

is_sensitive_path() {
    # Keep this in Bash. Spawning tr once per file dominates large previews.
    local path="${1:-}" restore=false result=1
    if ! shopt -q nocasematch; then
        shopt -s nocasematch
        restore=true
    fi
    case "${path##*/}" in
        .env.example|*.env.example) ;;
        .env|.env.*|*.env|*.pem|*.key|*.p12|*.pfx|*.token|*.secret|id_rsa|id_ed25519|*credentials*.json|auth-profiles.json)
            result=0 ;;
    esac
    if [[ "$restore" == true ]]; then shopt -u nocasematch; fi
    return "$result"
}

check_staged_sensitive_paths() {
    local found=false
    local path complete=false
    while IFS= read -r -d '' path; do
        if [[ -z "$path" ]]; then complete=true; break; fi
        if is_sensitive_path "$path"; then
            error "检测到敏感文件名，已停止提交"
            found=true
        fi
    done < <(git diff --cached --no-renames -z --name-only --diff-filter=ACMT && printf '\0')
    [[ "$complete" == true ]] || return 1

    [[ "$found" == false ]]
}

# =============================================================================
# 状态检查
# =============================================================================

check_status() {
    print_header "同步状态检查"
    
    cd "$WORKSPACE_DIR"
    
    # 检查是否是 Git 仓库
    if [[ ! -d ".git" && ! -f ".git" ]]; then
        warn "工作区目录不是 Git 仓库"
        info "文件列表："
        ls -la
        return
    fi
    
    # Git 状态
    echo -e "\n${BLUE}${BOLD}=== Git 状态 ===${NC}"
    git status --short
    
    # 提交历史
    echo -e "\n${BLUE}${BOLD}=== 最近提交 ===${NC}"
    if git rev-parse --verify HEAD >/dev/null 2>&1; then git log --oneline -5; fi
    
    # 远程信息
    echo -e "\n${BLUE}${BOLD}=== 远程仓库 ===${NC}"
    local remote_url
    remote_url=$(git remote get-url origin 2>/dev/null || true)
    printf 'origin\t%s\n' "$(redact_remote_url "$remote_url")"
    
    # 与远程的差异
    echo -e "\n${BLUE}${BOLD}=== 与远程差异 ===${NC}"
    local current_branch
    current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")
    if git rev-parse --verify "origin/$current_branch" &> /dev/null; then
        local remote_ahead
        local local_ahead
        remote_ahead=$(git rev-list --count "HEAD..origin/$current_branch" 2>/dev/null || echo "0")
        local_ahead=$(git rev-list --count "origin/$current_branch..HEAD" 2>/dev/null || echo "0")
        
        if [[ "$remote_ahead" != "0" || "$local_ahead" != "0" ]]; then
            info "本地领先远程：$local_ahead 个提交"
            info "远程领先本地：$remote_ahead 个提交"
        else
            success "本地与远程同步"
        fi
    else
        warn "远程分支不存在"
    fi
}

# =============================================================================
# 预览变更
# =============================================================================

# A trailing empty record distinguishes an empty tree from a failed Git command.
# --no-renames keeps every record self-contained, even with tabs or line breaks.
preview_changes() {
    local entry flags path kind complete=false
    local added=0 modified=0 deleted=0 blocked=0 partial=0
    print_header "本地变更"
    while IFS= read -r -d '' entry; do
        if [[ -z "$entry" ]]; then complete=true; break; fi
        flags="${entry:0:2}"
        path="${entry:3}"
        case "$flags" in
            *D*) deleted=$((deleted+1)); kind='-' ;;
            '??'|*A*) added=$((added+1)); kind='+' ;;
            *) modified=$((modified+1)); kind='~' ;;
        esac
        if [[ "$kind" != '-' ]] && is_sensitive_path "$path"; then
            blocked=$((blocked+1))
            printf '  ! [敏感文件名已隐藏]\n'
        else
            printf '  %s %q\n' "$kind" "$path"
        fi
        if [[ "$flags" != '??' && "$flags" != ' '* && "$flags" != *' ' ]]; then
            partial=$((partial+1))
        fi
    done < <(git --no-optional-locks -C "$WORKSPACE_DIR" status --porcelain=v1 -z \
        --no-renames --untracked-files=all && printf '\0')
    [[ "$complete" == true ]] || { error "读取 Git 状态失败"; return 1; }
    printf 'added=%d modified=%d deleted=%d blocked=%d partial=%d\n' \
        "$added" "$modified" "$deleted" "$blocked" "$partial"
    if ((blocked || partial)); then
        error "请先处理敏感文件或部分暂存的文件，已停止自动提交"
        return 1
    fi
}

# =============================================================================
# 执行同步
# =============================================================================

execute_sync() {
    cd "$WORKSPACE_DIR"
    
    preview_changes || return 1

    # 步骤 1: 拉取远程更新
    if [[ "$DO_PULL" == true ]]; then
        print_header "步骤 1: 拉取远程更新"
        
        if [[ "$DRY_RUN" == true ]]; then
            info "[预览] git pull origin $GITHUB_BRANCH --rebase"
        else
            if git pull --rebase --autostash origin "$GITHUB_BRANCH"; then
                success "拉取成功"
                preview_changes || return 1
            else
                error "拉取失败，停止同步；请先处理冲突"
                return 1
            fi
        fi
    fi
    
    # 步骤 2: 添加变更
    print_header "步骤 2: 添加变更"
    
    local changes
    changes=$(git status --porcelain)
    if [[ -z "$changes" ]]; then
        success "没有变更，跳过提交"
        return
    fi
    
    if [[ "$DRY_RUN" == true ]]; then
        info "[预览] git add -A"
        info "[预览] 变更内容："
        while IFS= read -r path; do
            printf '  %s\n' "$path"
        done <<< "$changes"
    else
        git add -A
        if ! check_staged_sensitive_paths; then
            error "已停止提交。请从暂存区移除敏感文件并补充目标仓库的 .gitignore"
            return 1
        fi
        local change_count
        change_count=$(echo "$changes" | wc -l | tr -d ' ')
        info "已添加 $change_count 个变更"
    fi
    
    # 步骤 3: 提交变更
    print_header "步骤 3: 提交变更"
    
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local commit_msg="🐉 Auto-sync: $timestamp"
    
    if [[ "$DRY_RUN" == true ]]; then
        info "[预览] git commit -m \"$commit_msg\""
    else
        if git commit -m "$commit_msg"; then
            success "提交成功"
        else
            error "提交失败，已停止推送"
            return 1
        fi
    fi
    
    # 步骤 4: 推送
    if [[ "$DO_PUSH" == true ]]; then
        print_header "步骤 4: 推送到 GitHub"
        
        if [[ "$DRY_RUN" == true ]]; then
            info "[预览] git push origin $GITHUB_BRANCH"
        else
            if git push origin "$GITHUB_BRANCH"; then
                success "推送成功到 $GITHUB_REPO"
                info "查看：https://github.com/$GITHUB_REPO"
            else
                error "推送失败，请检查网络和认证"
                exit 1
            fi
        fi
    fi
    
    # 完成
    print_header "同步完成"
    success "🐉 海底龙宫 - OpenClaw 配置已同步"
    if [[ -n "$LOG_FILE" ]]; then
        info "日志：$LOG_FILE"
    fi
}

# =============================================================================
# 主流程
# =============================================================================

main() {
    trap cleanup EXIT
    parse_args "$@"
    load_config || return 2
    if [[ "$DRY_RUN" == true || "$STATUS_ONLY" == true ]]; then
        export GIT_OPTIONAL_LOCKS=0 GIT_NO_LAZY_FETCH=1 GIT_TERMINAL_PROMPT=0
    else
        init_log
    fi
    
    print_banner
    
    check_prerequisites
    
    # 选择执行模式
    if [[ "$STATUS_ONLY" == true ]]; then
        check_status
    elif [[ "$DRY_RUN" == true ]]; then
        info "${YELLOW}🔍 预览模式 - 不会执行实际同步${NC}"
        preview_changes
    else
        execute_sync
    fi
    
    echo ""
    info "同步会话结束"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
