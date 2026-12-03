#!/usr/bin/env bash
# PostToolUse hook on the Agent tool: show in the conversation which model a sub
# agent runs on. A background agent reports at launch, a foreground one when it
# returns; both carry the model Claude Code resolved in tool_response.
input=$(cat)
model=$(jq -r '.tool_response.resolvedModel // empty' <<<"$input" 2>/dev/null)
[ -n "$model" ] || exit 0
agent=$(jq -r '.tool_input.subagent_type // .tool_response.agentType // "general-purpose"' <<<"$input")
desc=$(jq -r '.tool_input.description // empty' <<<"$input")
jq -n --arg m "🤖 ${agent} → ${model}${desc:+ (${desc})}" '{systemMessage: $m}'
