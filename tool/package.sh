#!/bin/bash
# Build local artifacts from a committed tree. This script never publishes.
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=packages/arkanode_app_control
version=$(awk '/^version:/{print $2}' "$sdk/pubspec.yaml")
console=$(awk '/^version:/{print $2}' apps/admin/pubspec.yaml)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$console" == "$version"+* ]] || {
  echo "SDK and console versions must match." >&2
  exit 1
}
[[ -z "$(git status --porcelain)" ]] || {
  echo "Commit or set aside local changes before packaging." >&2
  exit 1
}
source_only=false
if [[ "${1:-}" == --source-only ]]; then
  source_only=true
  shift
fi
output=${1:-dist/$version}
if [[ -e "$output" ]]; then
  echo "Select a new output directory to keep the previous artifacts." >&2
  exit 1
fi
cmp LICENSE "$sdk/LICENSE"
cmp LICENSE apps/admin/LICENSE
if git ls-files | grep -E '(^|/)([.]env($|[.])|[.]link[.]json|[.]temp/|[.]private/|key[.]properties|local[.]properties)|[.](jks|keystore|p8|p12|pem)$' | grep -v '^[.]env[.]example$'; then
  echo "Refusing to package local settings." >&2
  exit 1
fi
if git grep -IlE 'sb_secret_[a-zA-Z0-9._-]{12,}|sb_publishable_[a-zA-Z0-9._-]{24,}|eyJ[A-Za-z0-9_-]{20,}[.]eyJ|BEGIN (EC |RSA |OPENSSH )?PRIVATE KEY'; then
  echo "Review possible credentials before packaging." >&2
  exit 1
fi

python3 tool/check_release.py
work=$(mktemp -d /tmp/appcontrol.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
out="$work/files"
mkdir "$out"
src=arkanode-app-control-$version
pkg=arkanode_app_control-$version
mac=Arkanode-App-Control-$version-macOS
git archive --format=tar.gz --prefix="$src/" --output="$out/$src.tar.gz" HEAD
# Archive the SDK tree directly so nested .gitattributes also apply to gradlew.bat.
git archive --format=tar.gz --mtime="$(git show -s --format=%cI HEAD)" --prefix="$pkg/" --output="$out/$pkg.tar.gz" "HEAD:$sdk"
tar -xzf "$out/$src.tar.gz" -C "$work"
tar -xzf "$out/$pkg.tar.gz" -C "$work"
for tree in "$src" "$pkg"; do
  cmp LICENSE "$work/$tree/LICENSE"
  if find "$work/$tree" -type l -print | grep .; then
    echo "Unexpected symlink in source distribution." >&2
    exit 1
  fi
done
cmp LICENSE "$work/$src/apps/admin/LICENSE"
cmp LICENSE "$work/$src/$sdk/LICENSE"
cmp "$work/$src/$sdk/THIRD_PARTY_NOTICES.md" "$work/$pkg/THIRD_PARTY_NOTICES.md"
diff -qr "$work/$src/$sdk" "$work/$pkg"
test -s "$work/$pkg/THIRD_PARTY_NOTICES.md"
test -s "$work/$pkg/example/lib/main.dart"
test -s "$work/$src/docs/assistant-setup.md"
test -s "$work/$src/docs/release-$version.md"
test -s "$work/$src/supabase/migrations/20261217213411_localized_content.sql"

if [[ "$source_only" == false ]]; then
  # Build only from the archive so ignored files, absolute checkout paths and
  # development settings never become inputs to the application.
  (
    cd "$work/$src/apps/admin"
    flutter pub get --enforce-lockfile
    flutter build macos --release --no-pub
  )
  app="Arkanode App Control.app"
  package="$work/$mac"
  mkdir "$package"
  ditto --norsrc "$work/$src/apps/admin/build/macos/Build/Products/Release/$app" "$package/$app"
  contents="$package/$app/Contents"
  codesign --verify --deep --strict "$package/$app"
  for arch in arm64 x86_64; do
    lipo -archs "$contents/MacOS/Arkanode App Control" | grep -qw "$arch"
    for framework in "$contents"/Frameworks/*.framework; do
      lipo -archs "$framework/$(basename "$framework" .framework)" | grep -qw "$arch"
    done
  done
  test "$(plutil -extract CFBundleShortVersionString raw "$contents/Info.plist")" = "$version"
  test "$(plutil -extract CFBundleVersion raw "$contents/Info.plist")" = "${console#*+}"
  cp LICENSE "$package/"
  cp "$work/$src/docs/macOS.txt" "$package/README.txt"
  gzip -dc "$contents/Frameworks/App.framework/Resources/flutter_assets/NOTICES.Z" > "$package/THIRD_PARTY_NOTICES.txt"
  grep -q 'The Flutter Authors' "$package/THIRD_PARTY_NOTICES.txt"
  ditto -c -k --norsrc --keepParent "$package" "$out/$mac.zip"
  ditto -x -k "$out/$mac.zip" "$work/check"
  codesign --verify --deep --strict "$work/check/$mac/$app"
  cmp LICENSE "$work/check/$mac/LICENSE"
fi
(
  cd "$out"
  shopt -s nullglob
  shasum -a 256 ./*.tar.gz ./*.zip > SHA256SUMS
  shasum -a 256 -c SHA256SUMS
)
mkdir -p "$(dirname "$output")"
mkdir "$output"
cp "$out"/* "$output/"
printf 'Local artifacts for %s in %s\n' "$(git rev-parse --short HEAD)" "$output"
