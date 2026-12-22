#!/bin/bash
# Scan only local data. No repository contents are sent to a scanner service.
set -euo pipefail
cd "$(dirname "$0")/.."
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64)
    platform=linux_x64
    digest=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb ;;
  Darwin-arm64)
    platform=darwin_arm64
    digest=b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5 ;;
  *) echo "Use Gitleaks 8.30.1 manually on this architecture." >&2; exit 1 ;;
esac
[[ "$(git rev-parse --is-shallow-repository)" == false ]] || {
  echo "Full history required. Fetch all revisions first." >&2
  exit 1
}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
curl -fsSL --retry 2 --max-time 90 \
  "https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_${platform}.tar.gz" \
  -o "$work/scanner.tar.gz"
echo "$digest  $work/scanner.tar.gz" | shasum -a 256 -c -
tar -xzf "$work/scanner.tar.gz" -C "$work" gitleaks
"$work/gitleaks" git --redact --log-opts="--all --diff-merges=first-parent" .
if [[ $# -gt 0 ]]; then
  "$work/gitleaks" dir --redact "$1"
fi
