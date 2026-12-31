#!/usr/bin/env bash
set -euo pipefail

test_root=$(mktemp -d)
trap 'rm -rf -- "$test_root"' EXIT
original_exit_trap=$(trap -p EXIT)

# shellcheck source=openclaw-sync.sh
source "$(dirname "$0")/../openclaw-sync.sh"
test "$(trap -p EXIT)" = "$original_exit_trap"

remote_matches_repo "https://github.com/example/config.git" "example/config"
remote_matches_repo "git@github.com:example/config.git" "example/config"
if remote_matches_repo "https://github.com/example/other.git" "example/config"; then
  echo "不匹配的远端不应通过核对" >&2
  exit 1
fi
test "$(redact_remote_url 'https://user:token@github.com/example/config.git')" = "https://***@github.com/example/config.git"

is_sensitive_path ".env"
is_sensitive_path "keys/client.PEM"
(
  shopt -u nocasematch
  is_sensitive_path $'keys/a\nb.PEM'
  if shopt -q nocasematch; then exit 1; fi
  shopt -s nocasematch
  is_sensitive_path "auth-profiles.JSON"
  shopt -q nocasematch
)
if is_sensitive_path ".env.example" || is_sensitive_path "config/settings.json"; then
  echo "公开示例或普通配置不应被误报" >&2
  exit 1
fi

(
  DO_PULL=false
  DO_PUSH=false
  parse_args -fp
  test "$DO_PULL" = true
  test "$DO_PUSH" = true
)

if (parse_args --config >/dev/null 2>&1); then
  echo "缺少配置文件路径时应报错" >&2
  exit 1
fi
if (parse_args --workspace >/dev/null 2>&1); then
  echo "缺少工作区路径的参数不应被接受" >&2
  exit 1
fi

workspace="$test_root/workspace"
git init -q -b main "$workspace"
git -C "$workspace" config user.name "Test User"
git -C "$workspace" config user.email "test@example.com"
printf '%s\n' safe > "$workspace/config.txt"
git -C "$workspace" add config.txt
git -C "$workspace" commit -qm "initial"
git -C "$workspace" remote add origin "https://github.com/example/config.git"

WORKSPACE_DIR="$workspace"
GITHUB_REPO="example/config"
GITHUB_BRANCH="main"
DO_PULL=false
DO_PUSH=false
check_prerequisites >/dev/null

expect_preflight_failure() {
  if (check_prerequisites >/dev/null 2>&1); then
    echo "前置检查漏报：$1" >&2
    exit 1
  fi
}

git -C "$workspace" remote set-url --add --push origin https://github.com/example/config.git
git -C "$workspace" remote set-url --add --push origin https://github.com/example/elsewhere.git
expect_preflight_failure "多个推送目标"
git -C "$workspace" config --unset-all remote.origin.pushurl
git -C "$workspace" remote set-url --push origin https://github.com/example/other.git
expect_preflight_failure "推送目标不匹配"
git -C "$workspace" config --unset-all remote.origin.pushurl
git -C "$workspace" switch -qc local-work
expect_preflight_failure "分支不匹配"
git -C "$workspace" switch -q main

# Create a real, local conflict. Neither branch has any network operations.
git -C "$workspace" switch -qc other
printf 'other\n' > "$workspace/config.txt"
git -C "$workspace" commit -qam other
git -C "$workspace" switch -q main
printf 'main\n' > "$workspace/config.txt"
git -C "$workspace" commit -qam main
if git -C "$workspace" merge other >/dev/null 2>&1; then exit 1; fi
expect_preflight_failure "索引冲突"
git -C "$workspace" merge --abort
check_prerequisites >/dev/null

# CLI configuration, dry-run and failure handling must stay offline.
script="$test_root/openclaw-sync.sh"
cp "$(dirname "$0")/../openclaw-sync.sh" "$script"
settings="$test_root/settings with spaces.json"
printf '%s\n' '{"workspace":"workspace","repo":"example/config","branch":"main"}' > "$settings"
mkdir "$test_root/bin"
export REAL_GIT TRACE
REAL_GIT=$(command -v git)
TRACE="$test_root/operations"
cat > "$test_root/bin/git" <<'WRAPPER'
#!/usr/bin/env bash
case " $* " in
  *" ls-remote "*|*" pull "*|*" fetch "*|*" push "*|*" add "*|*" commit "*)
    echo attempted >> "$TRACE"
    exit 78 ;;
esac
exec "$REAL_GIT" "$@"
WRAPPER
chmod +x "$test_root/bin/git"
cli() { PATH="$test_root/bin:$PATH" bash "$script" "$@"; }
printf 'one\n' > "$workspace/有 空格"
printf 'two\n' > "$workspace/"$'line\nbreak'
printf 'three\n' > "$workspace/tracked"
git -C "$workspace" add tracked
git -C "$workspace" commit -qm "fixture"
rm "$workspace/tracked"
printf 'modified\n' >> "$workspace/config.txt"
cp "$workspace/.git/index" "$test_root/before"
cli -c "$settings" -n -fp > "$test_root/plan"
grep -q 'added=2 modified=1 deleted=1 blocked=0 partial=0' "$test_root/plan"
test ! -e "$TRACE"
test ! -e "$test_root/logs"
cmp "$test_root/before" "$workspace/.git/index"

for invalid in '{}' '[]' '{"repo":"a/b","push":true}' '{"workspace":"a","workspace":"b"}' \
  '{"branch":"main\nother"}' '{"repo":42}' '{"workspace":""}' 'bad'; do
  echo "$invalid" > "$test_root/invalid.json"
  rc=0
  cli -c "$test_root/invalid.json" -n >/dev/null 2>&1 || rc=$?
  test "$rc" -eq 2
done

echo '{"workspace":"absent","repo":"example/config","branch":"other"}' > "$test_root/override.json"
OPENCLAW_SYNC_BRANCH=main cli --workspace "$workspace" --config "$test_root/override.json" --status >/dev/null
OPENCLAW_SYNC_WORKSPACE="$workspace" cli --workspace nowhere -c "$settings" --dry-run >/dev/null
mkdir "$workspace/sub"
if cli -c "$settings" -w "$workspace/sub" -n >/dev/null 2>&1; then exit 1; fi

printf 'private\n' > "$workspace/.env.local"
if cli -c "$settings" -n > "$test_root/plan"; then exit 1; fi
grep -q 'blocked=1' "$test_root/plan"
if cli -c "$settings" >/dev/null 2>&1; then exit 1; fi
test ! -e "$TRACE"
cmp "$test_root/before" "$workspace/.git/index"
rm "$workspace/.env.local"
git -C "$workspace" add config.txt
printf 'unstaged\n' >> "$workspace/config.txt"
if cli -c "$settings" > "$test_root/plan"; then exit 1; fi
grep -q 'partial=1' "$test_root/plan"
test ! -e "$TRACE"

printf '%s\n' secret > "$workspace/.env"
git -C "$workspace" add -f .env
(
  cd "$workspace"
  if check_staged_sensitive_paths >/dev/null 2>&1; then
    echo "敏感文件名应阻止自动提交" >&2
    exit 1
  fi
)

test ! -e "$test_root/deleted"
if grep -Fq 'gh repo delete' "$(dirname "$0")/../init-github-repo.sh"; then
  echo "初始化脚本不应删除远端仓库" >&2
  exit 1
fi

printf '%s\n' "同步边界测试通过"
