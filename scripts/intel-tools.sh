#!/usr/bin/env bash
# Install pinned official builds of CI tools into /usr/local: Homebrew ships no Intel macOS bottles, so brew
# builds them from source, LLVM and Rust included for uv and fish, past every job's time limit.
# usage: intel-tools.sh uv|xcodegen|fish...
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true ]] || { echo "error: $0 writes to /usr/local and runs only on a GitHub runner" >&2; exit 1; }
[[ $# -gt 0 ]] || { echo "usage: $0 uv|xcodegen|fish..." >&2; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fetch() {
  curl -fsSL --retry 3 -o "$tmp/$1" "https://github.com/$2"
  echo "$3  $tmp/$1" | shasum -a 256 -c -
}

for tool in "$@"; do
  case "$tool" in
    uv)
      fetch uv.tar.gz astral-sh/uv/releases/download/0.13.17/uv-x86_64-apple-darwin.tar.gz \
        eb37547e938896bcaa35fb0d7e52b41cb5f62cf4e41f5ea5cc676216e8ef25ff
      tar -xzf "$tmp/uv.tar.gz" -C "$tmp"
      sudo install -m 755 "$tmp/uv-x86_64-apple-darwin/uv" "$tmp/uv-x86_64-apple-darwin/uvx" /usr/local/bin/
      ;;
    xcodegen)
      fetch xcodegen.zip yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip \
        85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
      unzip -q "$tmp/xcodegen.zip" -d "$tmp"
      sudo install -m 755 "$tmp/xcodegen/bin/xcodegen" /usr/local/bin/
      sudo cp -R "$tmp/xcodegen/share/xcodegen" /usr/local/share/
      ;;
    fish)
      fetch fish.pkg fish-shell/fish-shell/releases/download/4.9.3/fish-4.9.3.pkg \
        fb489929e25e66b8c026a1da8935f68f828134e115a1706f360ed73149b843a9
      sudo installer -pkg "$tmp/fish.pkg" -target /
      ;;
    *) echo "error: no pinned build for '$tool'" >&2; exit 2 ;;
  esac
  "/usr/local/bin/$tool" --version
done
