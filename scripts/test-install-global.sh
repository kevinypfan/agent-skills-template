#!/usr/bin/env bash
# install-global.sh 的情境測試，聚焦 ~/.claude/settings.json 合併與 global/claude/ 的 script。
# 每個情境用 mktemp 建一個假 HOME，不碰真實的 ~。用法：bash scripts/test-install-global.sh
set -u
repo=$(cd "$(dirname "$0")/.." && pwd -P)
inst="$repo/scripts/install-global.sh"
command -v jq >/dev/null || { echo "需要 jq"; exit 2; }
fail=0; pass=0; tmps=()
check() { if eval "$2"; then pass=$((pass+1)); echo "  ok   $1"; else fail=$((fail+1)); echo "  FAIL $1"; fi; }
fresh() { H=$(mktemp -d "${TMPDIR:-/tmp}/install-test ${1:-x}.XXXXXX"); tmps+=("$H"); mkdir -p "$H/.claude"; S="$H/.claude/settings.json"; }
run() { HOME="$H" bash "$inst" --no-codex "$@" 2>&1; }
trap 'rm -rf "${tmps[@]}"' EXIT
HOOK='[ ! -f "$HOME/.claude/agent-skills-template/agent-model.sh" ] || bash "$HOME/.claude/agent-skills-template/agent-model.sh"'
LEGACY='[ ! -f "$HOME/.claude/agent-skills-template/subagent-model.sh" ] || bash "$HOME/.claude/agent-skills-template/subagent-model.sh"'
HCH='[ ! -f "$HOME/.claude/agent-skills-template/hc-sender.sh" ] || bash "$HOME/.claude/agent-skills-template/hc-sender.sh"'
SL='[ ! -f "$HOME/.claude/agent-skills-template/statusline.sh" ] || bash "$HOME/.claude/agent-skills-template/statusline.sh"'
hooks() { jq -c '[.hooks.PostToolUse[]?.hooks[]?.command]' "$S"; }
hchooks() { jq -c '[.hooks.UserPromptSubmit[]?.hooks[]?.command]' "$S"; }

echo "1. 全新安裝（沒有 settings.json），HOME 含空白"
fresh
out=$(run); check "dry-run 不建 settings.json" '[ ! -e "$S" ]'
check "dry-run 列出要加 hook" 'grep -q "加入  ~/.claude/settings.json 的 PostToolUse:Agent hook" <<<"$out" && grep -q "加入  ~/.claude/settings.json 的 UserPromptSubmit hook（hc 來源）" <<<"$out"'
run --apply >/dev/null
check "hook 指令寫字面 \$HOME、matcher 是 Agent" '[ "$(jq -r ".hooks.PostToolUse[0].matcher" "$S")" = Agent ] && [ "$(hooks)" = "$(jq -nc --arg c "$HOOK" "[\$c]")" ]'
check "UserPromptSubmit hook 寫字面 \$HOME、沒有 matcher" '[ "$(hchooks)" = "$(jq -nc --arg c "$HCH" "[\$c]")" ] && [ "$(jq -r ".hooks.UserPromptSubmit[0] | has(\"matcher\")" "$S")" = false ]'
check "statusLine 寫字面 \$HOME" '[ "$(jq -r .statusLine.command "$S")" = "$SL" ]'
check "三個 symlink 指回 repo" '[ "$(readlink "$H/.claude/agent-skills-template/agent-model.sh")" = "$repo/global/claude/agent-model.sh" ] && [ "$(readlink "$H/.claude/agent-skills-template/hc-sender.sh")" = "$repo/global/claude/hc-sender.sh" ] && [ "$(readlink "$H/.claude/agent-skills-template/statusline.sh")" = "$repo/global/claude/statusline.sh" ]'
check "hook 指令在含空白的 HOME 下可執行" '[ "$(echo "{}" | HOME="$H" bash -c "$HOOK"; echo rc=$?)" = "rc=0" ]'
before=$(cat "$S"); out=$(run --apply)
check "重跑 idempotent" '[ "$before" = "$(cat "$S")" ] && grep -q "建立 0、更新 0、移除 0、已裝 [0-9]*、衝突跳過 0" <<<"$out"'
check "重跑 --quiet 不出聲" '[ -z "$(run --apply --quiet)" ]'
run --uninstall >/dev/null
check "uninstall 拿掉三筆，剩 {}" '[ "$(jq -c . "$S")" = "{}" ]'
check "uninstall 拿掉 symlink 與空目錄" '[ ! -e "$H/.claude/agent-skills-template" ]'
check "script 不存在時 hook 指令安靜結束" '[ "$(echo "{}" | HOME="$H" bash -c "$HOOK"; echo rc=$?)" = "rc=0" ]'
check "script 不存在時 hc hook 指令安靜結束" '[ "$(echo "{}" | HOME="$H" bash -c "$HCH"; echo rc=$?)" = "rc=0" ]'
check "script 不存在時 statusLine 指令安靜結束" '[ "$(echo "{}" | HOME="$H" bash -c "$SL"; echo rc=$?)" = "rc=0" ]'

echo "2. 既有設定：別的 hook、自己的 statusLine"
fresh
echo '{"model":"opus","statusLine":{"type":"command","command":"my-line"},"hooks":{"PostToolUse":[{"hooks":[{"type":"command","command":"other"}]}],"Stop":[{"hooks":[{"type":"command","command":"s"}]}]}}' > "$S"
out=$(run --apply)
check "自己的 statusLine 不動" '[ "$(jq -r .statusLine.command "$S")" = my-line ]'
check "自己的 statusLine 不算衝突" 'grep -q "衝突跳過 0" <<<"$out"'
check "--quiet 不為 statusLine 出聲" '[ -z "$(run --apply --quiet)" ]'
check "別的 hook 保留、本筆接在後面" '[ "$(hooks)" = "$(jq -nc --arg c "$HOOK" "[\"other\",\$c]")" ]'
check "其他 key 保留" '[ "$(jq -r .model "$S")" = opus ] && [ "$(jq -r ".hooks.Stop[0].hooks[0].command" "$S")" = s ]'
run --uninstall >/dev/null
check "uninstall 不碰別人的設定" '[ "$(hooks)" = "[\"other\"]" ] && [ "$(jq -r .statusLine.command "$S")" = my-line ] && [ "$(jq -r ".hooks.Stop[0].hooks[0].command" "$S")" = s ]'

echo "3. settings.json 是 symlink（dotfiles）"
fresh; mkdir -p "$H/dotfiles"; echo '{}' > "$H/dotfiles/settings.json"; ln -s "$H/dotfiles/settings.json" "$S"
run --apply >/dev/null
check "仍是 symlink，目標檔有寫入" '[ -L "$S" ] && [ "$(jq "[.hooks.PostToolUse[]]|length" "$H/dotfiles/settings.json")" = 1 ]'

echo "4. settings.json 指向唯讀檔"
fresh; mkdir -p "$H/ro"; echo '{}' > "$H/ro/settings.json"; chmod 444 "$H/ro/settings.json"; ln -s "$H/ro/settings.json" "$S"
out=$(run --apply); rc=$?
check "不中止、報衝突、不留暫存檔" '[ "$rc" = 0 ] && grep -q "不可寫入" <<<"$out" && [ -z "$(ls "$H/.claude" | grep "settings.json\.")" ] && [ "$(cat "$H/ro/settings.json")" = "{}" ]'
check "失敗不顯示加入" '! grep -q "加入  ~/.claude/settings.json" <<<"$out"'
chmod 644 "$H/ro/settings.json"

echo "4b. 已安裝後 settings.json 變唯讀，再 uninstall"
fresh; run --apply >/dev/null; chmod 444 "$S"
out=$(run --uninstall)
check "不謊報移除" '! grep -q "移除  ~/.claude/settings.json" <<<"$out"'
check "保留 script，不留懸空的 hook" '[ -L "$H/.claude/agent-skills-template/agent-model.sh" ] && [ -L "$H/.claude/agent-skills-template/hc-sender.sh" ] && [ -L "$H/.claude/agent-skills-template/statusline.sh" ] && grep -q "保留" <<<"$out"'
chmod 644 "$S"

echo "5. 目標位置已有別人的檔案"
fresh; mkdir -p "$H/.claude/agent-skills-template"; echo 'echo mine' > "$H/.claude/agent-skills-template/agent-model.sh"
out=$(run --apply)
check "別人的檔案不動、hook 不寫入" '[ "$(cat "$H/.claude/agent-skills-template/agent-model.sh")" = "echo mine" ] && [ "$(hooks)" = "[]" ]'
check "同一原因只算一次衝突" 'grep -q "衝突跳過 1" <<<"$out"'
check "statusLine 照樣裝" '[ "$(jq -r .statusLine.command "$S")" = "$SL" ]'

echo "6. 合法 JSON 但型別不符"
for bad in '{"hooks":[]}' '{"statusLine":"x"}' '{"hooks":{"PostToolUse":{}}}'; do
  fresh; echo "$bad" > "$S"
  out=$(run --apply); rc=$?
  check "不中止：$bad" '[ "$rc" = 0 ] && grep -q "^完成" <<<"$out"'
  check "沒寫入就不顯示加入：$bad" '! grep -q "加入  ~/.claude/settings.json 的 PostToolUse" <<<"$out" || [ "$(jq -c "[.hooks.PostToolUse[]?.hooks[]?.command]" "$S")" = "$(jq -nc --arg c "$HOOK" "[\$c]")" ]'
done
fresh; echo '{"statusLine":"x"}' > "$S"; run --apply >/dev/null
check "格式不對的 statusLine 也算使用者自己的，不覆寫" '[ "$(jq -r .statusLine "$S")" = x ]'

echo "7. 非法 JSON"
fresh; echo '{not json' > "$S"
out=$(run --apply)
check "不動檔案、報衝突" '[ "$(cat "$S")" = "{not json" ] && grep -q "不是合法的 JSON" <<<"$out"'
out=$(run --uninstall)
check "uninstall 只提醒" 'grep -q "未處理" <<<"$out" && ! grep -q "衝突" <<<"$out"'

echo "7b. uninstall 遇到沒有 .hooks 的 PostToolUse 項目"
fresh; run --apply >/dev/null
jq '.hooks.PostToolUse += [{"matcher":"x"}, "junk"]' "$S" > "$S.new" && mv "$S.new" "$S"
out=$(run --uninstall)
check "本筆移除、其他項目保留" '[ "$(jq -c .hooks.PostToolUse "$S")" = "[{\"matcher\":\"x\"},\"junk\"]" ] && grep -q "移除  ~/.claude/settings.json 的 PostToolUse:Agent hook" <<<"$out"'

echo "10. 另一個 install-global.sh 拿著鎖"
fresh; mkdir "$H/.claude/.agent-skills-template.lock"
out=$(run --apply)
check "拿不到鎖就跳過，不建 settings.json" '[ ! -e "$S" ] && grep -q "鎖住" <<<"$out"'
rmdir "$H/.claude/.agent-skills-template.lock"
run --apply >/dev/null
check "鎖釋放後正常安裝、結束後不留鎖" '[ "$(hooks)" = "$(jq -nc --arg c "$HOOK" "[\$c]")" ] && [ ! -e "$H/.claude/.agent-skills-template.lock" ]'

echo "11. conventions.local.md 設 claude_settings: false"
for form in '| `claude_settings` | `false` | |' 'claude_settings: false'; do
  fresh; mkdir -p "$H/.agents"; printf '%s\n' "$form" > "$H/.agents/conventions.local.md"
  out=$(run --apply)
  check "不碰 settings.json：$form" '[ ! -e "$S" ] && grep -q "claude_settings: false" <<<"$out" && grep -q "衝突跳過 0" <<<"$out"'
  check "--quiet 不出聲：$form" '[ -z "$(run --apply --quiet)" ]'
done
fresh; run --apply >/dev/null; mkdir -p "$H/.agents"; echo 'claude_settings: false' > "$H/.agents/conventions.local.md"
run --uninstall >/dev/null
check "opt-out 後 uninstall 仍清掉本腳本的兩筆" '[ "$(jq -c . "$S")" = "{}" ]'

echo "12. 寫回前的防護（用假的 jq 包裝模擬）"
fake_jq() {
  mkdir -p "$H/bin"
  cat > "$H/bin/jq" <<'SH'
#!/usr/bin/env bash
case "$FAKE_JQ_MODE:$*" in
  truncate:*'| length > 0'*) : > "$HOME/.claude/settings.json" ;;   # 查詢時，別的程式把檔案清空
  empty:*'+= [{matcher'*) exit 0 ;;                                    # 寫入時 jq 輸出空字串並回傳 0
esac
exec "$REAL_JQ" "$@"
SH
  chmod +x "$H/bin/jq"
}
run_fake() { HOME="$H" PATH="$H/bin:$PATH" REAL_JQ=$(command -v jq) FAKE_JQ_MODE=$1 bash "$inst" --no-codex --apply 2>&1; }
fresh; fake_jq; echo '{"model":"opus"}' > "$S"
out=$(run_fake truncate)
check "處理中被清空：報衝突、不當成 {} 重寫" 'grep -q "在處理中被清空" <<<"$out" && [ ! -s "$S" ] && ! grep -q "加入  ~/.claude/settings.json" <<<"$out"'
fresh; fake_jq; echo '{"model":"opus"}' > "$S"
out=$(run_fake empty)
check "jq 輸出空內容：不寫回、原本設定完整" 'grep -q "寫入失敗（加入 PostToolUse:Agent hook、加入 UserPromptSubmit hook（hc 來源））" <<<"$out" && [ "$(jq -r .model "$S")" = opus ] && [ "$(hooks)" = "[]" ]'

echo "8. hook script"
ah() { bash "$repo/global/claude/agent-model.sh" | jq -r .systemMessage; }
msg=$(echo '{"tool_input":{"subagent_type":"scout","description":"找檔案"},"tool_response":{"status":"async_launched","resolvedModel":"claude-haiku-x"}}' | ah)
check "背景 agent：派出時顯示 agent 與 model" '[ "$msg" = "🤖 scout → claude-haiku-x (找檔案)" ]'
msg=$(echo '{"tool_input":{},"tool_response":{"status":"completed","agentType":"web-fetch","resolvedModel":"claude-opus-x"}}' | ah)
check "前景 agent：沒有 subagent_type 時用 agentType" '[ "$msg" = "🤖 web-fetch → claude-opus-x" ]'
msg=$(printf '%s' '{"tool_input":{"subagent_type":"","description":"a\nb\u001b[31m"},"tool_response":{"agentType":"web-fetch","resolvedModel":"m"}}' | ah)
check "空的 subagent_type 往下 fallback、控制字元換成空白" '[ "$msg" = "🤖 web-fetch → m (a b [31m)" ]'
msg=$(jq -nc --arg d "$(printf 'x%.0s' $(seq 1 120))" '{tool_input:{subagent_type:"s",description:$d},tool_response:{resolvedModel:"m"}}' | ah)
check "description 截到 80 字" '[ "$msg" = "🤖 s → m ($(printf "x%.0s" $(seq 1 80)))" ]'
check "回傳沒有 model 時安靜結束" '[ "$(echo "{\"tool_response\":{}}" | bash "$repo/global/claude/agent-model.sh"; echo rc=$?)" = "rc=0" ]'

echo "8a. hc-sender script（假的 hc）"
mkdir -p "$H/hcbin"; cat > "$H/hcbin/hc" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$HC_CALLS"
case "$3" in
  t3j) printf '%s' '{"labels":{"where":"sdk / 2"},"title":"上版\u001b[31m準備"}' ;;
  t4) printf '%s' '{"cwd":"/x/proj","title":null}' ;;
  t5) printf '%s' '{"labels":"bad","cwd":"/a/very-long-repository-name-that-goes-on-and-on-past-sixty-chars-yes","title":"a\u202eb\u200bc；t6 = x（y）"}' ;;
  t7) exec sleep 5 ;;
  *) exit 1 ;;
esac
SH
chmod +x "$H/hcbin/hc"; export HC_CALLS="$H/hc-calls"
hs() { PATH="$H/hcbin:$PATH" bash "$repo/global/claude/hc-sender.sh"; }
out=$(jq -nc '{prompt:"<hc from=\"t3j\">a</hc> <hc from=\"t4 lane\">b</hc> <hc from=\"t3j\">c</hc> <hc from=\"t9\">d</hc> <hc from=\"$(rm -rf x)\">e</hc>"}' | hs)
check "顯示 where（標題），控制字元換成空白" '[ "$(jq -r .systemMessage <<<"$out")" = "📨 hc 來源：t3j = sdk / 2（上版 [31m準備）；t4 = proj；t9 = 查不到（可能已關閉）" ]'
check "附給模型的 context 含對照" 'jq -e ".hookSpecificOutput.hookEventName == \"UserPromptSubmit\" and (.hookSpecificOutput.additionalContext | contains(\"- t3j = sdk / 2\"))" <<<"$out" >/dev/null'
check "同一來源只查一次、不合格式的位址不查" '[ "$(cat "$HC_CALLS")" = "$(printf "get --json t3j\nget --json t4\nget --json t9")" ]'
out=$(jq -nc '{prompt:"<hc from=\"t5\">a</hc> <hc from=\"--x/t6\">b</hc>"}' | hs)
check "labels 型別不對時改用 cwd 最後一段；刪掉方向字元、換掉分隔符" '[ "$(jq -r .systemMessage <<<"$out")" = "📨 hc 來源：t5 = very-long-repository-name-that-goes-on-and-on-past-sixty-cha（abc t6 = x y ）" ]'
s0=$(date +%s); out=$(jq -nc '{prompt:"<hc from=\"t7\">a</hc>"}' | hs)
check "hc 卡住時 2 秒左右放棄" '[ $(( $(date +%s) - s0 )) -le 4 ] && [ "$(jq -r .systemMessage <<<"$out")" = "📨 hc 來源：t7 = 查不到（可能已關閉）" ]'
check "沒有 hc 標記時不輸出" '[ -z "$(echo "{\"prompt\":\"hi\"}" | hs)" ]'
mkdir -p "$H/jqbin"; ln -s "$(command -v jq)" "$H/jqbin/jq"
check "沒有 hc 指令時安靜結束" '[ "$(jq -nc "{prompt:\"<hc from=\\\"t1\\\">x</hc>\"}" | HOME="$H" PATH="$H/jqbin:/usr/bin:/bin" bash "$repo/global/claude/hc-sender.sh"; echo rc=$?)" = "rc=0" ]'

echo "8a2. 已裝舊版（只有 PostToolUse hook），升級加入 hc hook"
fresh; run --apply >/dev/null
jq --arg c "$HCH" '.hooks.UserPromptSubmit |= map(.hooks |= map(select(.command != $c)) | select(.hooks | length > 0)) | if .hooks.UserPromptSubmit == [] then del(.hooks.UserPromptSubmit) else . end | .model = "opus"' "$S" > "$S.new" && mv "$S.new" "$S"
rm "$H/.claude/agent-skills-template/hc-sender.sh"; before=$(jq -c 'del(.hooks.UserPromptSubmit)' "$S")
out=$(run --apply)
check "PostToolUse 顯示已裝、只加入 hc hook" 'grep -q "已裝  ~/.claude/settings.json 的 PostToolUse:Agent hook" <<<"$out" && grep -q "加入  ~/.claude/settings.json 的 UserPromptSubmit hook（hc 來源）" <<<"$out" && ! grep -q "加入  ~/.claude/settings.json 的 PostToolUse" <<<"$out"'
check "其他設定不動、hc hook 寫入" '[ "$(jq -c "del(.hooks.UserPromptSubmit)" "$S")" = "$before" ] && [ "$(hchooks)" = "$(jq -nc --arg c "$HCH" "[\$c]")" ]'

echo "8b. 從舊版（SubagentStop hook）升級"
fresh; mkdir -p "$H/.claude/agent-skills-template"; ln -s "$repo/global/claude/subagent-model.sh" "$H/.claude/agent-skills-template/subagent-model.sh"
jq -n --arg c "$LEGACY" '{hooks:{SubagentStop:[{hooks:[{type:"command",command:$c,timeout:10}]},{hooks:[{type:"command",command:"other"}]}]}}' > "$S"
out=$(run)
check "dry-run 列出要移除舊 hook 與舊 script 的斷連結、不動檔案" 'grep -q "移除  ~/.claude/settings.json 的舊版 SubagentStop hook" <<<"$out" && grep -q "移除  ~/.claude/agent-skills-template/subagent-model.sh" <<<"$out" && [ -L "$H/.claude/agent-skills-template/subagent-model.sh" ] && [ "$(jq -c "[.hooks.SubagentStop[].hooks[].command]" "$S")" = "$(jq -nc --arg c "$LEGACY" "[\$c,\"other\"]")" ]'
mkdir -p "$H/bin"; cat > "$H/bin/jq" <<'SH'
#!/usr/bin/env bash
case "$*" in *'|= map('*|*'+= [{matcher'*) echo x >> "$HOME/jq-writes" ;; esac
exec "$REAL_JQ" "$@"
SH
chmod +x "$H/bin/jq"
HOME="$H" PATH="$H/bin:$PATH" REAL_JQ=$(command -v jq) bash "$inst" --no-codex --apply >/dev/null 2>&1; rm -rf "$H/bin"
check "升級只寫一次 settings.json（移除舊 hook 與加入新 hook 合併）" '[ "$(wc -l < "$H/jq-writes" | tr -d " ")" = 1 ]'
check "舊 hook 移除、別人的 SubagentStop 保留" '[ "$(jq -c "[.hooks.SubagentStop[].hooks[].command]" "$S")" = "[\"other\"]" ]'
check "新 hook 加上" '[ "$(hooks)" = "$(jq -nc --arg c "$HOOK" "[\$c]")" ]'
check "舊 script 的斷連結清掉" '[ ! -L "$H/.claude/agent-skills-template/subagent-model.sh" ]'
before=$(cat "$S")
check "升級後重跑 --quiet 不出聲、內容不變" '[ -z "$(run --apply --quiet)" ] && [ "$before" = "$(cat "$S")" ]'
fresh; jq -n --arg c "$LEGACY" '{hooks:{SubagentStop:[{hooks:[{type:"command",command:$c}]}]}}' > "$S"
run --uninstall >/dev/null
check "uninstall 也清掉舊 hook" '[ "$(jq -c . "$S")" = "{}" ]'
fresh; run --apply >/dev/null; jq --arg c "$LEGACY" '.hooks.SubagentStop = [{hooks:[{type:"command",command:$c}]}]' "$S" > "$S.new" && mv "$S.new" "$S"
run --uninstall >/dev/null
check "新舊 hook 並存時 uninstall 兩筆都清掉" '[ "$(jq -c . "$S")" = "{}" ]'
fresh; mkdir -p "$H/.agents"; echo 'claude_settings: false' > "$H/.agents/conventions.local.md"
jq -n --arg c "$LEGACY" '{hooks:{SubagentStop:[{hooks:[{type:"command",command:$c}]}]}}' > "$S"; before=$(cat "$S")
run --apply >/dev/null
check "opt-out 時 --apply 不動舊 hook" '[ "$before" = "$(cat "$S")" ]'
run --uninstall >/dev/null
check "opt-out 時 --uninstall 仍清掉舊 hook" '[ "$(jq -c . "$S")" = "{}" ]'
fresh; jq -n --arg c "$LEGACY" '{hooks:{SubagentStop:[{hooks:[{type:"command",command:$c}]}]}}' > "$S"; chmod 444 "$S"
out=$(run --apply)
check "升級寫入失敗：報衝突、不謊報移除或加入" 'grep -q "不可寫入（移除舊版 SubagentStop hook、加入 PostToolUse:Agent hook、" <<<"$out" && ! grep -q "移除  ~/.claude/settings.json\|加入  ~/.claude/settings.json 的 PostToolUse" <<<"$out" && [ "$(jq -c "[.hooks.SubagentStop[].hooks[].command]" "$S")" = "$(jq -nc --arg c "$LEGACY" "[\$c]")" ]'
chmod 644 "$S"

echo "8c. ~/.claude/agent-skills-template 裡別人的東西不清"
fresh; d="$H/.claude/agent-skills-template"; mkdir -p "$d" "$H/elsewhere"; echo x > "$H/elsewhere/t"
ln -s "$H/elsewhere/t" "$d/other-link"; echo mine > "$d/mine.sh"
run --apply >/dev/null
check "--apply 後 repo 外的 symlink 與一般檔都在" '[ -L "$d/other-link" ] && [ "$(cat "$d/mine.sh")" = mine ]'
run --uninstall >/dev/null
check "--uninstall 後也都在" '[ -L "$d/other-link" ] && [ "$(cat "$d/mine.sh")" = mine ]'


echo "9. statusline script"
line=$(jq -nc --arg c "$repo" '{cwd:$c,model:{display_name:"M"},context_window:{used_percentage:12.6}}' | bash "$repo/global/claude/statusline.sh")
check "顯示 model 與 context 用量" 'grep -q "| M | ctx:13%" <<<"$line"'
line=$(jq -nc --arg c "${HOME}2/x" '{cwd:$c}' | bash "$repo/global/claude/statusline.sh")
check "HOME 前綴相同的路徑不縮寫成 ~" '! grep -q "~2/x" <<<"$line"'

echo; echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
