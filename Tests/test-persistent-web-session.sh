#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
test_root="$(mktemp -d /private/tmp/openai-dashboard-web-session.XXXXXX)"
test_app="$test_root/PersistentWebSessionTest.app"
test_binary="$test_app/Contents/MacOS/PersistentWebSessionTest"
module_cache="/private/tmp/openai-dashboard-module-cache"

cleanup() {
  rm -rf "$test_root"
}
trap cleanup EXIT

mkdir -p "$test_app/Contents/MacOS"
swiftc -parse-as-library -module-cache-path "$module_cache" \
  "$repo_root/Tests/PersistentWebSessionTests.swift" \
  -framework AppKit -framework WebKit -o "$test_binary"

plutil -create xml1 "$test_app/Contents/Info.plist"
plutil -insert CFBundleIdentifier -string "com.xbguan.openai-dashboard.persistence-test" \
  "$test_app/Contents/Info.plist"
plutil -insert CFBundleExecutable -string "PersistentWebSessionTest" \
  "$test_app/Contents/Info.plist"
plutil -insert NSAppTransportSecurity -xml '<dict><key>NSAllowsLocalNetworking</key><true/></dict>' \
  "$test_app/Contents/Info.plist"
codesign --force --sign "OpenAIBar Local Signing" "$test_app"

for store_kind in default named; do
  "$test_binary" cleanup "$store_kind"
  "$test_binary" seed "$store_kind"
  "$test_binary" verify "$store_kind"
  "$test_binary" cleanup "$store_kind"
done
