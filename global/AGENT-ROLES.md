# 委派角色（sub agents）

全域安裝自 `agent-skills-template`（`scripts/install-global.sh`）：角色本體在 `~/.agents/roles/`。
專案有同名角色（`.agents/roles/`、`.claude/agents/`、`.codex/agents/`）時以專案版為準；專案的 `CLAUDE.md` / `AGENTS.md` 對派工另有規定時，也以專案為準。

scout 找、runner 跑、reviewer 挑、worker 做、architect 判（見 `~/.agents/roles/README.md`）。

**主動派工，不必等使用者點名**：
- 跨多檔／多目錄的搜尋、找同一份邏輯的其他實作 → `scout`
- 會吐大量輸出或耗時超過一兩分鐘的指令 → `runner`（輸出不進主 context 是重點）；改完 code 後的 test／lint／build 一律派，不因為指令小就自己跑
- 改動達 3 檔以上、或動到對外契約的 diff → `reviewer`
- spec 已明確且與主線討論脫鉤的實作 → `worker`
- 要動 API 形狀 / schema / 部署順序，或有多個做法要取捨 → `architect`

**派出去就不等**：派工前用一行告訴使用者派了什麼、為什麼（不必等回覆；使用者回「你做」就收回自己做）。派出去後主線繼續做不依賴結果的事——self-review diff、草擬 commit message／PR 描述、讀下一步要動的檔案；結果回來再判讀。主線在等待期間**不改交辦範圍內的檔案**（runner 正在測的、worker 正在改的）；真的要改就先等它回來。決定能否 commit 的驗證（含 `commit-push-pr` 的驗證閘門）要等結果、且綠燈要綁定內容指紋（`~/.agents/roles/README.md`「派出去之後」），不能先往下走。

**交辦要給齊**：objective、必要 context、可改範圍、禁止碰的範圍、完成條件、驗證指令（模板見 `~/.agents/roles/README.md`「交辦模板」）。結果由主線複核：worker 的 diff 要親自看過、runner 的失敗由主線判讀；角色不 commit / push。

**多 issue 調度**：一次處理多個 issue、要開多條 agent 線時，主 session 用 skill `orchestrate-issues`（各線跑 `fix-issue`）；主 session 自己的 sub agent 仍依上面的政策派。

**臨時開 agent session 委派**（使用者請你用 terminal multiplexer 開新 session／tab 把任務丟過去，當下 session 繼續做別的事）：
- `agent_kind` 與 `agent_start_args` 照 conventions 取值，優先序同 `.agents/conventions.md`：專案 > `~/.agents/conventions.local.md` > 預設。啟動時一定要帶 `agent_start_args`，沒帶會落回 agent 預設的權限模式，跑到一半停下來等確認。
- 指令照 `.agents/skills/_multiplexer/<multiplexer>.md`的「啟動 agent」與「送指令給 agent」（repo 沒有就用 `~/.agents/skills/_multiplexer/`；用哪個 multiplexer 依該目錄 README 判斷）。包括：第一則任務怎麼送（hc 在啟動時一起帶，herdr 是啟動後再 prompt）、prompt 先寫成暫存檔再傳、Codex 要加 `--no-daemon`（hc、herdr 都是）、首次信任資料夾的對話框要讀畫面處理。
- 開完讀一次畫面，確認權限模式符合 `agent_start_args`（例如 Claude Code 狀態列顯示 `bypass permissions on`）。不符就關掉重開，不要在錯的模式下繼續丟任務。

**Herdr App（hc）與舊 herdr 的分流**：使用者說「用 herdr／hc 開 pane、跑 agent、跑指令」時，先看環境——有 `HC_TERMINAL_ID`（Herdr App，herdr-core）就先跑 `hc --skill` 讀手冊並照它做；上游 `herdr` skill 只在 `HERDR_ENV=1`（舊 herdr TUI）時用。該 skill 由 skills CLI 從 `herdrdev/herdr` 安裝，本機修改會在更新時被蓋掉，所以分流寫在這裡、不改 skill。

**hc 訊息的來源寫成人看得懂的名字**：`<hc from="t3j">` 的 `t3j` 是 terminal 位址，使用者在 Herdr App 手動開的分頁沒有名字，光看位址認不出是哪一個。對使用者轉述或發問時寫成「專案 / 分頁（標題）」，例如「my-app / 2（修登入 bug）」，位址只留給 `hc` 指令用。Claude Code 的 `UserPromptSubmit` hook（`global/claude/hc-sender.sh`）會把對照附在輸入旁；沒有對照時自己跑 `hc get --json <位址>`，看 `labels.where` 與 `title`。用 `hc send` 主動找別的 session 時，訊息開頭附上自己的 `labels.where`（`hc get --json "$HC_TERMINAL_ID"`），對方不必再查。

**不要派**：已知檔案的單點查詢、一兩行的改動、需要當下對話脈絡才判斷得出來的問題——sub agent 拿不到這段對話，把背景重打一遍比自己做還慢，而且它只回摘要、細節會遺失。

# 請使用者做決定

適用於直接和使用者對話的 session；sub agent 和非互動呼叫（`claude -p`、`codex exec`）不發問，把待決事項照下面三段寫進回報。專案的 `CLAUDE.md` / `AGENTS.md` 對發問方式另有規定時，以專案為準。

遇到設計取捨，或使用者沒參與過的技術細節（ADR、架構、演算法）要請使用者決定時，先在回覆裡把每一題寫成三段，再發問：
1. **情境**：用具體的人、數字、時間點，說明會發生什麼事。例如：「週一小明買進，手續費算出 142 元；週三修正捨入的 bug 後重啟，系統重算 log，週一那筆變成 141 元，小明的歷史自己變了。」
2. **要決定的是**：用一句話說明要選什麼。
3. **各做法的代價**：做法 A（建議）怎麼做、代價是什麼；做法 B 怎麼做、代價是什麼。全部用白話寫，術語第一次出現時附上解釋；提到 finding 編號、ADR 編號或內部代號時，一併說明它指什麼。

寫完說明才發問（Claude Code 用 AskUserQuestion；Codex 在對話中列出編號選項）：
- 選項標籤對應前面的 A、B、C，description 用一句話重述代價。
- question 文字要能單獨看懂，至少留一句白話情境，因為對話框可能蓋住前面的說明。
- 題目多時排出優先順序，分輪問。skill 或流程規定要使用者確認的項目（Discuss、不採納、resolve 他人 thread、API 或破壞性變更、merge、刪除）全部問完；其餘可逆的小決定可以照建議處理，並告訴使用者之後可以改。

單純的偏好題（檔名、commit message 用詞）可以直接問；skill 定義的確認步驟照 skill 的格式問。
