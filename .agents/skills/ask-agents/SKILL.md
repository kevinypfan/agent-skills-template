---
name: ask-agents
description: 把一個問題或 review 打包丟給機器上「另一家」AI agent CLI（在 Claude Code 裡問 codex、在 Codex 裡問 claude；agy 點名才加）拿第二意見，再彙整共識與分歧。使用時機：(1) 使用者說「問 codex」「問 claude」「問 gemini/agy」「找別的 agent/model 看看」「second opinion」「交叉驗證」「會診」，(2) 卡在難題想要外部視角，(3) 想讓多個聰明 model 一起 review 一段 code 或一個設計決策，(4) 使用者明確呼叫 /ask-agents。
compatibility: Requires at least one of codex / claude / agy CLI on PATH (the one you are NOT running in)
---

> This skill should only be invoked explicitly by the user or other skills.

## 先決定照哪一份跑

本 skill 可能同時裝在 repo 與全域（`~/.agents/skills/`），開工前先做這兩件事：

1. 你正在讀的這份若**不在當前 repo 根（`git rev-parse --show-toplevel`）之內**，就是全域版——例如 `~/.agents/skills/ask-agents/SKILL.md`，或工具把 symlink 解析成實際路徑後顯示的其他目錄（全域安裝用 symlink，常見於 Codex）。全域版先看 repo 根：有 `.agents/skills/ask-agents/SKILL.md`，或有 `.claude/skills/ask-agents/SKILL.md` 且它不是只轉交到 `.agents/skills/ask-agents/SKILL.md` 的薄 stub → **改讀 repo 那份照做，本檔以下全部不適用**。專案版通常客製過（label、tracker、流程），全域版只在專案沒有時補位。
2. 下文所有 `.agents/…` 路徑：repo 根有該檔就用 repo 的，沒有就用 `~/.agents/…` 同名檔（`~` 展開成家目錄絕對路徑再讀）。

## User Input

```text
<使用者參數（由呼叫端帶入）>
```

You **MUST** consider the user input before proceeding (if not empty). The user input may contain:
- 要問的問題 / 要 review 的目標（diff、檔案、設計決策）
- 點名哪些 agent（「也問 agy」「兩個都問」「只問 gemini」）
- 對輸出的期待（要結論、要風險清單、要投票…）

## 這個 skill 在做什麼、為什麼

同一個問題讓**不同家**的 model（Claude、GPT、Gemini）各自獨立看一次，價值在於**視角互補**：
訓練資料、盲點、預設偏好都不同，共識代表答案穩健，分歧往往正好指出問題裡沒說清楚的部分。
所以品質瓶頸在「prompt 打包得夠不夠自足」——外部 agent 看不到這個對話的上下文，只看得到你給它的 prompt 和它自己能讀到的 repo 檔案。

**預設組合依你所在的 host 決定**（問自家沒有意義——同一批盲點）：

| 你在哪個 host | 預設問 | 點名才加 | 不問 |
|---|---|---|---|
| Claude Code | codex（`gpt-6.2-sol`, medium） | agy（`gemini-3.1-pro-high`） | claude |
| Codex | claude（`fable`, high） | agy | codex |

codex 預設用中階檔位、不開 sub agent，為的是省額度。使用者點名「用最強的」「深入看」時，只有那一次改用 `gpt-6.3-astra`、high，sub agent 仍不開。

使用者說「都問」「多方意見」= 另外兩家全上。所有外部 agent 都用**唯讀**模式——只能讀 repo、跑唯讀命令，不能改檔案。

## Workflow

### Step 1: 打包 prompt（品質關鍵）

把問題寫成一份自足的 prompt，存到 `$SCRATCHPAD/ask-agents/prompt.md`
（`$SCRATCHPAD` 指 system prompt 給的 scratchpad 目錄；沒有這個變數的環境（如 Codex）用 `mktemp -d` 建一個、後續步驟沿用同一路徑；走檔案是為了避免 shell quoting 地獄）。

寫 prompt 時記住外部 agent 的處境：
- **它在同一個 repo 的 cwd 下執行、可以自己讀檔案**——給「檔案路徑 + 該看哪裡」，不要把大段 code 或整包 diff 貼進 prompt。review 分支時給 base ref，讓它自己 `git diff <base>...HEAD`
- **它沒有這個對話的記憶**——一段話講清楚系統背景、問題本身、已知約束與已排除的選項
- **它只能用唯讀工具**——prompt 裡明講「你只能讀檔與跑 `git diff/log/show`、`rg`、`sed -n`，不要嘗試寫檔或跑測試」，免得它浪費回合去試被拒的指令
- **明確要求輸出形狀**——例如「先給結論，再列理由與風險，最後給具體建議；如果你認為前提有誤請直說」。鼓勵它反駁，不要只找附和
- 領域詞保持原文即可，三家 model 都讀得懂中文

### Step 2: 平行呼叫（背景執行）

high reasoning 可能跑好幾分鐘，一律背景執行；要問多家時**同一則訊息裡一起發**。

**呼叫前先查冷卻**：每個要問的 agent 先用 Bash 執行 `bash .agents/skills/ask-agents/scripts/cooldown.sh check <agent>`（`<agent>` = `codex` / `claude` / `agy`）。exit 1 → 這家還在額度冷卻中，**不呼叫**，把它印出的那行（冷卻到何時、原因）當作「不可用」回報給呼叫端；全部要問的都在冷卻中就直接結束，讓呼叫端走 fallback。使用者說額度回來了 → `cooldown.sh clear <agent>`。 `check` 的 exit 不是 0 也不是 1（script 不存在、用法錯）→ 當作可用，照常呼叫，並在回報註明冷卻檢查失敗。

**額度用完時記冷卻**：先判斷「沒有答案」：codex 是 `-o` 回覆檔空或沒產生；claude 是 exit code 不是 0，或回覆檔只有一段 usage limit 訊息（claude 的錯誤會印在 stdout，也就是回覆檔裡）；agy 是回覆檔空或只有錯誤。再看錯誤訊息：**codex 只看 log 裡 `ERROR` 開頭的行**（它的 log 會回顯整份 prompt，prompt 裡常有 quota、limit 之類的字，整份或最後幾行 grep 都會誤判）；claude、agy 看各自 log 的最後 20 行；claude 看它回覆檔裡那段訊息。出現 usage limit／quota／credit／「hit your limit」一類 → 執行 `cooldown.sh set <agent> <時間> "<錯誤摘要一句>"`。時間：訊息寫「try again in 3 hours」→ `3h`；「resets at 14:00」→ `14:00`；「try again at Dec 22nd, 2026 1:25 AM」→ `"2026-12-22 01:25"`（script 會換算本地時間）；都沒寫 → conventions 的 `ask_agents_cooldown`（預設 `5h`）。**rate limit（429、每分鐘次數）不記冷卻**，那是幾秒到幾分鐘的事；其他失敗（網路、model not supported、prompt 問題）也不記。`set` exit 3（鎖拿不到）→ 照常回報不可用，並註明冷卻沒記成。

**codex**（在 Claude Code 裡預設必問）：

```bash
codex exec --sandbox read-only --skip-git-repo-check --no-subagents \
  -m gpt-6.2-sol -c model_reasoning_effort=medium \
  -o "$SCRATCHPAD/ask-agents/codex-answer.md" \
  - < "$SCRATCHPAD/ask-agents/prompt.md" > "$SCRATCHPAD/ask-agents/codex-log.txt" 2>&1
```

- `--no-subagents`：codex 預設會自己再開 sub agent，用量常比主 agent 還多（實測一次就用完低額度方案的 5 小時額度）。CLI 太舊、不認得這個 flag 時改用 `-c features.multi_agent=false`
- `-` = 從 stdin 讀 prompt；`-o` 把**乾淨的最終回覆**寫到檔案（stdout 混著 thinking 與 token 統計，導到 `codex-log.txt` 只用來判斷失敗原因，不要從那裡撈答案）
- **判斷有沒有答案要看檔案內容，不要看 exit code**：額度耗盡時 codex 常常 exit 0，但 `-o` 檔是空的或根本沒產生。空的就當 codex 不可用，看 `codex-log.txt` 判斷要不要記冷卻（見上），回報給呼叫端決定 fallback；**不要重試 codex**，額度不會因為再送一次就回來（model not supported 是例外，見「常見陷阱」的 model fallback）

**claude**（在 Codex 裡預設必問）：

```bash
claude -p --model fable --effort high \
  --tools "Read,Grep,Glob,Bash" \
  --allowedTools "Bash(git diff:*)" "Bash(git log:*)" "Bash(git show:*)" "Bash(rg:*)" "Bash(sed -n:*)" \
  --permission-mode dontAsk \
  --no-session-persistence \
  < "$SCRATCHPAD/ask-agents/prompt.md" > "$SCRATCHPAD/ask-agents/claude-answer.md" \
  2> "$SCRATCHPAD/ask-agents/claude-log.txt"
```

- `-p` 從 stdin 讀 prompt，預設 text 輸出**只有最終回覆**（無 thinking），直接重導向即可
- 唯讀 = `--tools` 只給讀取工具 + `--allowedTools` 白名單只放 git 讀取與 rg + `dontAsk`（白名單外的 Bash **靜默拒絕**、不會卡在互動提示）。這是 permission 層的 best-effort，不是 OS sandbox
- `--no-session-persistence`：不在 `~/.claude` 留 session；要追問就拿掉它、改 `--resume <session_id>`
- ⚠ **若 host 端有改寫指令的 hook**（如把 `git log` 改成 `rtk git log`），白名單要同時放改寫後的形式（`"Bash(rtk git log:*)"` …），否則連唯讀指令都會被拒；用 `--output-format json` 看 `permission_denials[].tool_input.command` 就知道實際送出的指令長什麼樣

**agy**（被點名時才問）：

```bash
agy --model gemini-3.1-pro-high --sandbox=true --print-timeout 15m \
  -p "$(cat "$SCRATCHPAD/ask-agents/prompt.md")" \
  > "$SCRATCHPAD/ask-agents/agy-answer.md" 2> "$SCRATCHPAD/ask-agents/agy-log.txt"
```

- ⚠ **所有 flag 必須在 prompt 之前**：agy 是 Go 式 flag 解析，第一個 positional argument 之後的 flag 全部**靜默忽略**
- `--sandbox=true` 要用等號形式
- `--print-timeout` 預設 5m，pro-high 會超時，先拉到 15m

### Step 3: 彙整回報

等背景任務完成後讀回覆檔彙整。**不要照單全收**：外部 agent 的具體宣稱（「第 N 行有 bug」「這個 API 行為是 X」）先對照 code 驗證過再轉述，錯的就標明「此點經查不成立」。

```markdown
## 各家意見
### codex (gpt-6.2-sol, medium)        ← 有問才有
### claude (fable, high)             ← 有問才有
### agy (gemini-3.1-pro-high)        ← 有問才有
（各段：重點摘要，不是全文轉貼）

## 共識
## 分歧
（誰說了什麼、為什麼不同——分歧點通常值得使用者親自裁決）

## 我的評估
（綜合外部意見與自己對 code 的驗證）
```

只問一家時省略共識/分歧，改成「<agent> 的意見」+「我的評估（含驗證結果）」。

## Review 場景的後續流程（可選）

review 對象是一個 PR 且使用者要求「發布結果」時，走三段式（tracker 指令見 `.agents/skills/_tracker/README.md`）：

1. **發布 review comment**（[tracker] 留 PR 總結 comment）：外部 agent 的 verdict + 逐條 findings，**每條標注驗證狀態**（已確認屬實 / 經查不成立 / 維持原判＋理由）
2. **修正並 push**：只 commit 本次修正相關的檔案——逐一 `git add <file>`，commit 後 `git show --stat HEAD` 確認沒掃進無關檔案
3. **追加處置 comment**：逐條「finding → 處置」對照表 + 維持原判的理由 + known limitations

「維持原判」是合法處置——外部意見是輸入不是裁決。

## 常見陷阱

1. **Codex 底下跑本 skill 需要網路**：`claude -p` / `agy` 是 Codex sandbox 裡的子進程，`read-only` 與預設 `workspace-write` 都**無網路**、會直接連不上 API。Codex 端要以 `--sandbox danger-full-access`（或 config 開 `network_access`）啟動本回合；反向（Claude Code 裡跑 codex）沒有這個問題
2. **agy flag 順序**：flag 在前、prompt 在後（靜默失敗）
3. **成本意識**：claude、agy 是最貴檔位；codex 雖然調低了，低額度方案仍很快用完。**一次只問一個 diff 或一個決策**，不要叫它評估整個 repo 或整個版本；範圍太大就先請使用者縮小。一份打包完整的 prompt 問一次，勝過來回好幾輪；追問用 `codex exec resume --last` / `claude --resume`
4. **model fallback**：codex 回 model not supported 時，從 `~/.codex/models_cache.json` 挑同級的 sol 系列；沒有合適的才拿掉 `-m` 用預設 model（可能是最貴的，回報要註明）；`fable` 不可用時退 `opus`；reasoning/effort 照原設定保留。回報標題寫**實際用到的** model
5. **model 名稱怎麼維護**：Claude 端一律寫別名（`fable` / `opus` / `sonnet` / `haiku`），CLI 自動解析成該系列最新版，不必改；Codex 沒有別名，換代時要手動更新本檔與 `.codex/agents/*.toml`（可用的 slug 見 `~/.codex/models_cache.json`）
6. **唯讀的意思**：外部 agent 不能跑會寫檔的驗證（測試會寫 target/、node_modules cache…）。需要測試結果時自己跑完貼進 prompt
7. **別把外部意見直接當結論丟給使用者**：你擁有最完整的對話脈絡，彙整與把關是你的責任
