#!/usr/bin/env bash
# PostToolUse hook on the Agent tool: show in the conversation which model a sub
# agent runs on. A background agent reports at launch, a foreground one when it
# returns; both carry the model Claude Code resolved in tool_response.
# The values come from the model's own tool call, so control characters are
# replaced and lengths capped before they reach the screen.
input=$(cat)
clean='select(type == "string" and . != "") | gsub("[[:cntrl:]]"; " ") | .[0:80]'
model=$(jq -r ".tool_response.resolvedModel | $clean" <<<"$input" 2>/dev/null)
[ -n "$model" ] || exit 0
agent=$(jq -r "(.tool_input.subagent_type | $clean) // (.tool_response.agentType | $clean) // \"general-purpose\"" <<<"$input")
desc=$(jq -r ".tool_input.description | $clean" <<<"$input")
jq -n --arg m "🤖 ${agent} → ${model}${desc:+ (${desc})}" '{systemMessage: $m}'
