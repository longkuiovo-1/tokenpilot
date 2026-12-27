#!/bin/sh
set -eu
# Use the same local CLI for status and interactive review, even when opened from Finder.
for cli in /Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex \
  /Applications/Codex.app/Contents/Resources/codex /opt/homebrew/bin/codex /usr/local/bin/codex; do
  [ -x "$cli" ] || continue
  cd "$HOME/Library/Application Support/TokenPilot"
  if [ "${1:-}" = "status" ]; then
    exec "$cli" app-server --disable plugins --listen stdio://
  fi
  echo "请审阅指向 TokenPilot/tokenpilot-hook 的事件。没有出现审阅提示时，请在 Codex 中输入 /hooks。"
  exec "$cli" --sandbox read-only
done
echo "未找到 Codex CLI。请在 Codex 设置的 Hooks 页面检查。" >&2
exit 1
