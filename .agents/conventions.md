# 專案慣例（複製 template 後**只需改這一檔**）

所有 issue-flow skill 執行時依下方「設定來源與優先序」取值；都沒寫的就用「預設」欄。
skill 本文**不得**硬編這些值，改值一律改這裡（個人偏好改個人覆寫層，見下）。
只是想在固定時機「多做一步」（合併前查外部檢查、專屬檢查清單、先讀領域文件）→ 不是 key，放 `.agents/extensions/`（見該目錄 README）。

## 設定來源與優先序

每個 key 依序找第一個**明確設定**的來源（例外：`autopilot` 取專案檔與個人檔中較保守的值，見該列）：

1. **專案** `.agents/conventions.md`（repo 根的本檔）——該 key 那列「本專案值」欄非空（`（同預設）` 也算明確設定為預設值）
2. **個人** `~/.agents/conventions.local.md`——只列要覆寫的 key，所有專案共用；不進 template repo、`scripts/install-global.sh` 不建立也不刪除
3. **template** `~/.agents/conventions.md`（全域安裝時是 symlink，指向 template repo 自己的本檔）——只取「預設」欄；專案檔不存在、或專案檔沒有該 key 那列時，改用文末「repo 沒有本檔時」的推斷規則

- 使用者在 user input 臨時指定的值（例如「這次不要自動 merge」）優先於以上全部，只影響本次、不寫檔。
- 回報／預覽要標出非專案設定的值來源：「（個人設定）」「（推斷自 <來源>）」「（預設）」。
- **個人偏好（yolo、自動 merge、autopilot…）不得寫進 template 的 `~/.agents/conventions.md`**：它是 symlink，寫進去等於改 template repo、會被 commit 成所有人的預設。skill 要保存設定時只寫個人檔或專案檔。

### 寫入規則（skill 保存使用者選擇時）

- 只改對應 key 那一列（沒有就在表尾新增），不重排、不改寫其他內容。
- 個人檔不存在就建立，格式：

```
# 個人 conventions 覆寫（~/.agents/conventions.local.md）

只列要覆寫的 key；優先序：專案 .agents/conventions.md > 本檔 > template 預設。

| key | 值 | 備註 |
|---|---|---|
| `auto_merge` | `false` | |
```

- 專案檔不存在就建立最小檔：本檔開頭兩段說明 + 主表表頭 + 要寫入的那幾列（四欄照主表；「預設」「用途」欄從 template 抄）。沒列出的 key 仍照上面的優先序往下找。

| key | 預設 | 本專案值 | 用途 |
|---|---|---|---|
| `tracker` | `auto` | `auto` | `auto` = `git remote get-url origin` 含 `github.com` → GitHub，否則 GitLab；可強制 `gitlab` / `github`。偵測細節見 `.agents/skills/_tracker/README.md` |
| `base_branch` | `main` | `main` | 開發分支：worktree 的 base、PR 的 target |
| `worktree_root` | `<repo 父目錄>/<repo 目錄名>-worktrees` | （同預設） | `create-worktree` 放 worktree 的目錄，子目錄 `issue-<number>-<slug>`（slug 與 branch 共用，見 `create-worktree`） |
| `branch_prefix` | `fix/` `feat/` `chore/` | （同預設） | 依 issue label 對應的分支前綴，規則見 `create-worktree` |
| `cleanup_roots` | （無；首次執行時詢問） | | `clean-disk` 掃描的根目錄（可多個，逗號分隔，如 `~/Project`）；跨 repo 的個人設定，通常寫在 `~/.agents/conventions.local.md` |
| `issue_labels_required` | （無） | | `create-issue` 每張 issue 必加的 label（逗號分隔；如 `team::backend`） |
| `issue_labels_type` | `bug` `feature` `maintenance` `doc` | | type label 名稱；tracker 有 scoped label（GitLab `type::bug`）就寫完整名 |
| `issue_labels_optional` | （無） | | priority / component 等選填 label 表，格式自由（skill 只在使用者提到時套用） |
| `pr_labels` | （無） | | `commit-push-pr` 建 PR 時加的 label |
| `pr_assignee` | `@me` | | 建 PR 的 assignee |
| `pr_template` | `auto` | | `commit-push-pr` 建 PR 的內文骨架：`auto` = repo 有自己的 PR/MR template 就用它（偵測路徑見 `_tracker/<tracker>.md`「repo 的 PR template」；只有非預設的 template 時會先問），沒有才用內建 `assets/pr-template.md`；`builtin` = 一律用內建；或填 repo 相對路徑指定一份 |
| `commit_scopes` | （無） | | Conventional Commits 的合法 scope 清單（如 `api, parser, web`）；空 = 不限制 |
| `commit_language` | 依 `git log` 主要語言 | （同預設） | commit message 的語言：看 `git log -30 --format=%s` 多數 subject 用哪種語言；repo 無歷史則英文。可強制寫 `英文` / `繁體中文` |
| `commit_trailer` | `Co-Authored-By: <agent>` | | commit message 結尾 trailer。Claude Code 用 `Co-Authored-By: Claude <noreply@anthropic.com>`；Codex 用 `Co-Authored-By: Codex <noreply@openai.com>` |
| `verify_commands` | （無） | | `commit-push-pr` Step 2.5 的驗證閘門：`<觸發條件（git status 路徑 regex）> → <指令>`，可多列。空 = 跳過閘門。範例：`^.{2} crates/.*\.rs$ → cd crates && make test` |
| `test_command` | （無） | | `fix-issue` Step 3、`resolve-review` Step 5 跑的測試指令（可依路徑分列） |
| `lint_command` | （無） | | `fix-issue` Step 3、`resolve-review` Step 5 跑的 lint 指令 |
| `language` | 繁體中文 | | 對話、issue、PR 內文的語言；專有名詞、技術術語、程式碼識別字、指令保留英文原文，不硬翻。commit message 語言另見 `commit_language` |
| `multiplexer` | `auto` | | `orchestrate-issues` 開 agent session 用的 terminal multiplexer：`auto` / `herdr` / `hc` / `none`（`auto` = `HERDR_ENV=1` → `herdr`，否則有 `HC_TERMINAL_ID` → `hc`，都沒有 → `none`）。偵測與動作對照見 `.agents/skills/_multiplexer/README.md` |
| `agent_kind` | 目前所在的 agent | | 調度時開新 session 啟動的 agent（`claude` / `codex`…） |
| `agent_start_args` | （無） | | 啟動 agent 的額外參數。yolo mode 在這裡開（Claude `--dangerously-skip-permissions`；Codex `--dangerously-bypass-approvals-and-sandbox`），預設關閉 |
| `auto_merge` | `false` | | **只管 `orchestrate-issues`**（單 session 的自動 merge 看 `autopilot`）：`true` = review 狀態 complete 且審查的 sha 等於要 merge 的 head 且無 blocker、CI 全綠、可合併、pre-merge 擴充點全通過（沒有則略）四項皆成立時自動 merge；`false` = 每個 PR merge 前問使用者 |
| `merge_method` | `merge` | | `merge` / `squash` / `rebase` |
| `merge_subject` | 依 `git log --merges` 慣例 | | merge commit subject 格式（如 `Merge pull request #<N> from <branch>`、`<PR title> (#<N>)`） |
| `delete_branch_after_merge` | `true` | | 收尾時是否刪除已 merge 的本地與遠端分支 |
| `max_parallel_lanes` | `4` | | 同時進行的 agent 線數上限 |
| `review_policy` | 改對外契約或 ≥3 檔派 reviewer | | 只管「何時呼叫 `review-pr`」（`orchestrate-issues` 5.1 讀它；門檻沿用 `global/AGENT-ROLES.md`） |
| `review_fanout` | 超過 10 檔或 diff 超過 1500 行 | | 只管 `review-pr` 內部「何時分組 fan-out 給 `reviewer` agent」；未達門檻由主對話逐檔審 |
| `adversarial_external` | `auto` | | `review-pr` 的 adversarial pass 怎麼跑：`auto` = 外部 agent（`ask-agents`）與 `reviewer` agent **同時跑**，`reviewer` 回來就能往下，外部晚到就併入、沒到就註明，之後的輪次補問外部一次（外部在冷卻中則只跑 `reviewer`）；`true` = 先外部、不可用才退 `reviewer`（舊預設）；`false` = 不外送，只派 `reviewer`，並在總結註明 |
| `adversarial_model` | （空：用 `reviewer` agent 定義的 model） | | `review-pr` 的 adversarial pass 派 `reviewer` 時改用的 Claude model 別名（`haiku` / `sonnet` / `opus` / `fable`），讓這一道和主對話用不同 model（值和主對話同系列時不套用，改用 `reviewer` agent 定義的 model）；只在 Claude Code 生效，Codex 照 `.codex/agents/reviewer.toml`。不影響分組 fan-out 與平常派的 `reviewer`，也不影響外部 agent |
| `ask_agents_cooldown` | `5h` | | 外部 agent 額度用完、錯誤訊息又沒給 reset 時間時，`ask-agents` 記下的冷卻時間；冷卻期間不再叫它，直接回報不可用（紀錄與解除見 `ask-agents`） |
| `autopilot` | `off` | | `fix-issue` → `commit-push-pr` → `review-pr` → `resolve-review` 這條鏈自己推進到哪裡：`off` = 每個確認點都問；`pr` = 開好 PR 並審一輪後停；`fix` = 循環修到「建議合併」後停、不 merge，修法會改變行為的先問；`merge` = 循環修到「建議合併」後過 merge 關卡自動 merge。`fix-issue` 的方案 proceed 一律照停。**不照一般優先序**：專案檔與個人檔都有設定時取較保守的（`off` < `pr` < `fix` < `merge`），讓個人能用 `off` 關掉專案開的 autopilot；細節與仍會停下的情況見 `.agents/skills/_autopilot/README.md` |
| `autopilot_max_rounds` | `3` | | `autopilot` 生效時 `review-pr` 最多跑到第幾輪（PR 上的總輪次）；到了仍未收斂就停下回報。不是正整數就用預設 |
| `claude_settings` | `true` | | `scripts/install-global.sh` 是否寫入 `~/.claude/settings.json`（PostToolUse:Agent hook、statusLine）；`false` = 不碰，`--uninstall` 仍會清掉本腳本加的設定（含舊版的 SubagentStop hook；opt-out 時 `--apply` 不清它，要等 `--uninstall`）。安裝腳本只讀 `~/.agents/conventions.local.md` 的這個 key（跨 repo 的個人設定），不讀專案檔 |

## 範例（填好的樣子）

```
tracker: gitlab
base_branch: develop
issue_labels_required: team::backend
issue_labels_type: type::bug, type::feature, type::maintenance, type::doc
issue_labels_optional:
  priority: priority::0（hotfix）… priority::3（有空再做）
  component: comp::api / comp::worker / comp::web
pr_labels: team::backend
commit_scopes: api, worker, web, infra
verify_commands:
  ^.{2} services/.*\.go$ → go test ./...
  ^.{2} web/.*\.tsx?$ → pnpm --filter web test
test_command: pnpm test <files>（TS）/ go test ./...（Go）
lint_command: pnpm run lint（TS）/ golangci-lint run（Go）
multiplexer: auto
agent_kind: claude
auto_merge: false
merge_method: squash
max_parallel_lanes: 3
```

## repo 沒有本檔時（全域安裝）

適用於：repo 根沒有自己的 `.agents/conventions.md`（你讀到的是全域安裝的 `~/.agents/conventions.md`），**或**專案檔存在但沒有某 key 那列——且個人 `~/.agents/conventions.local.md` 也沒有該 key。此時上表「本專案值」欄與上面的範例**都不適用**（那是 template 的示範值），該 key 依下表從**當前 repo** 推斷：

| key | 推斷方式 |
|---|---|
| `tracker` | 照上表 `auto` 規則 |
| `base_branch` | `git symbolic-ref --short refs/remotes/origin/HEAD` 去掉 `origin/`；失敗再依序看 `main` / `master` / `develop` 是否存在 |
| `worktree_root` / `branch_prefix` | 用「預設」欄；`git branch -r` 若明顯用別的前綴（如 `feature/`），跟著 repo |
| `issue_labels_*` / `pr_labels` | **不推斷**。要用時問使用者；不要自創 label |
| `pr_assignee` | `@me` |
| `pr_template` | `auto` |
| `commit_scopes` | 不限制，但 scope 盡量沿用 `git log -30 --format=%s` 已出現過的 |
| `commit_language` | 照上表規則 |
| `commit_trailer` | host 有給 commit attribution 指示（如 Claude Code 的 system reminder）就用 host 的；否則「預設」欄 |
| `test_command` / `lint_command` / `verify_commands` | 依序找第一個有寫的來源：repo 規範檔（`CLAUDE.md` / `AGENTS.md` / `CONTRIBUTING.md`）→ `Makefile` 的 test / check / lint target → `package.json` scripts → `Cargo.toml`（`cargo test` / `cargo clippy`）→ `pyproject.toml`（pytest / ruff）→ `.github/workflows` / `.gitlab-ci.yml` 實際跑的指令。多語言 repo 依改動路徑分列 |
| `language` | repo 規範檔的語言政策；沒寫就用「預設」欄 |
| `multiplexer` / `auto_merge` / `merge_method` / `delete_branch_after_merge` / `max_parallel_lanes` / `review_policy` / `review_fanout` / `adversarial_external` | 用「預設」欄；`orchestrate-issues` 首次使用時會引導設定並存進個人檔或專案檔 |
| `agent_kind` | 目前執行 skill 的 agent（Claude Code → `claude`、Codex → `codex`） |
| `claude_settings` | **不推斷**，預設 `true`；只認 `~/.agents/conventions.local.md` 的明確設定 |
| `agent_start_args` | **不推斷**，預設空（不開 yolo）；只接受使用者明確選擇 |
| `adversarial_model` | **不推斷**，預設空（用 `reviewer` agent 定義的 model）；只接受使用者明確設定 |
| `autopilot` | **不推斷**，預設 `off`；只接受使用者明確設定（專案檔或個人檔） |
| `autopilot_max_rounds` / `ask_agents_cooldown` | 用「預設」欄 |
| `merge_subject` | `git log --merges -10 --format=%s` 的主要格式；沒有 merge commit 就用 tracker 預設 |

規則：
- 推斷出來的值在預覽 / 回報裡標「（推斷自 <來源>）」，個人檔來的標「（個人設定）」，讓使用者一眼看出哪些不是專案設定值。
- 推斷不出、而當下步驟又必須用到 → 停下來問使用者，不要套示範值硬做。
- 同一 repo 反覆用到、推斷又不穩時，建議使用者在 repo 放一份 `.agents/conventions.md` 固定下來；只是個人偏好就放 `~/.agents/conventions.local.md`。
