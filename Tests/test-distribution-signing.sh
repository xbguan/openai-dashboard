#!/bin/zsh
set -euo pipefail

APP_PATH="${1:-.build/bundle/OpenAI 仪表盘.app}"
EXECUTABLE="${APP_PATH}/Contents/MacOS/OpenAIBar"

[[ -d "$APP_PATH" ]] || { echo "App not found: $APP_PATH" >&2; exit 1; }
[[ -x "$EXECUTABLE" ]] || { echo "Executable not found: $EXECUTABLE" >&2; exit 1; }

signature=$(codesign -dvvv "$APP_PATH" 2>&1)
if [[ "$signature" != *$'Signature=adhoc'* ]]; then
  echo "Expected an ad-hoc application signature with no certificate trust dependency" >&2
  exit 1
fi

if nm -u "$EXECUTABLE" | grep -Eq '_SecItem(Add|CopyMatching|Update|Delete|Import)'; then
  echo "The application executable must not access Keychain item APIs" >&2
  exit 1
fi

codesign --verify --deep --strict "$APP_PATH"
echo "PASS distribution signing has no runtime Keychain trust dependency"
