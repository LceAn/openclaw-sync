# 更新日志

本文件记录 openclaw-sync 的重要变更，格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)。

## [未发布] - 2026-12-31

### 修复

- 前置检查会拒绝未解决的索引冲突、与目标不一致的推送地址和多个推送地址。离线测试覆盖真实的本地分支冲突。

### 新增

- 新增严格 JSON 配置、离线预览与分项统计。核对仓库根目录、换行文件名和部分暂存，在 git add 前拦截敏感文件。

## [未发布] - 2026-08-30

### 新增
- 新增 `CHANGELOG.md` 与 `ROADMAP.md`。
- README 增加文档索引（含 PROJECT-PLAN.md 链接）。

### 说明
- 本次为文档整理，脚本行为与测试未改动。

## 历史概要

- 2026-08-05 `safety: verify sync target and sensitive paths` — 推送前核对工作区、分支与 origin，防止误同步。
- 2026-07-28 `docs: standardize README structure` — 标准化 README 结构。
- 2026-03-08 恢复原始 README（海底龙宫项目说明）。
