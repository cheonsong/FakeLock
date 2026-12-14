#!/bin/bash
# Release 빌드 → zip → Sparkle EdDSA 서명 → appcast.xml 생성. GitHub Actions와 로컬에서 같이 써요.
#
# 사용법: scripts/release.sh [빌드 번호] [버전]
#
# 인자·환경 변수
#   BUILD_NUMBER          CFBundleVersion(Sparkle이 비교하는 값, 단조 증가 정수). 인자가 우선이고, 둘 다 없으면 1이에요.
#                         CI에선 github.run_number.
#   APP_VERSION           CFBundleShortVersionString(X.Y.Z). 인자가 우선이고, 둘 다 없으면 project.yml의
#                         MARKETING_VERSION이에요. CI에선 scripts/next-version.sh가 계산한 값.
#   SPARKLE_PRIVATE_KEY   EdDSA 개인키(generate_keys -x로 내보낸 base64 한 줄).
#                         없으면 로컬에선 로그인 키체인의 키를 쓰고, CI(CI=true)에선 실패해요.
#   DOWNLOAD_URL_BASE     zip이 올라갈 주소의 앞부분. 기본값은 이 버전의 GitHub Release 다운로드 주소예요.
#   RELEASE_NOTES_FILE    appcast에 넣을 릴리스 노트(next-version.sh --notes로 만든 Markdown). '- '로 시작하는 줄만 써요.
#   RELEASE_NOTES         RELEASE_NOTES_FILE이 없을 때 쓸 한 줄 설명. 기본값은 HEAD 커밋 제목이에요.
#   OUTPUT_DIR            결과물 폴더. 기본값 dist
#
# 결과물: $OUTPUT_DIR/FakeLock-<버전>.zip, $OUTPUT_DIR/appcast.xml, $OUTPUT_DIR/release.env(TAG, ZIP 등)
set -euo pipefail
cd "$(dirname "$0")/.."

REPO_SLUG="cheonsong/FakeLock"
APP_NAME="FakeLock"
BUILD_NUMBER="${1:-${BUILD_NUMBER:-1}}"
OUTPUT_DIR="${OUTPUT_DIR:-dist}"
DERIVED="build/release"

fail() { echo "::error::$*" >&2; echo "error: $*" >&2; exit 1; }
step() { echo; echo "▸ $*"; }

[[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || fail "빌드 번호는 숫자여야 해요: $BUILD_NUMBER"
MARKETING_VERSION="${2:-${APP_VERSION:-}}"
if [[ -z "$MARKETING_VERSION" ]]; then
  MARKETING_VERSION="$(sed -n 's/^[[:space:]]*MARKETING_VERSION:[[:space:]]*"\{0,1\}\([^"]*\)"\{0,1\}[[:space:]]*$/\1/p' project.yml | head -n 1)"
  [[ -n "$MARKETING_VERSION" ]] || fail "project.yml에서 MARKETING_VERSION을 찾지 못했어요"
fi
MARKETING_VERSION="${MARKETING_VERSION#v}"
[[ "$MARKETING_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "버전은 X.Y.Z 꼴이어야 해요: $MARKETING_VERSION"
TAG="v${MARKETING_VERSION}"
ZIP_NAME="${APP_NAME}-${MARKETING_VERSION}.zip"
DOWNLOAD_URL_BASE="${DOWNLOAD_URL_BASE:-https://github.com/${REPO_SLUG}/releases/download/${TAG}}"
echo "버전 ${MARKETING_VERSION} (${BUILD_NUMBER}) · 태그 ${TAG}"

# 1. 빌드 ---------------------------------------------------------------------
step "xcodegen + Release 빌드 (ad-hoc 서명)"
command -v xcodegen >/dev/null || fail "xcodegen이 필요해요: brew install xcodegen"
xcodegen generate --quiet
xcodebuild -project FakeLock.xcodeproj -scheme FakeLock -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$DERIVED" \
  MARKETING_VERSION="$MARKETING_VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  build | tail -n 3

APP="$DERIVED/Build/Products/Release/${APP_NAME}.app"
PLIST="$APP/Contents/Info.plist"
[[ -d "$APP" ]] || fail "빌드 결과가 없어요: $APP"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")" == "$MARKETING_VERSION" ]] || fail "CFBundleShortVersionString이 다르게 들어갔어요"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PLIST")" == "$BUILD_NUMBER" ]] || fail "CFBundleVersion이 다르게 들어갔어요"
PUBLIC_KEY="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$PLIST")"
MIN_SYSTEM="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$PLIST")"
codesign --verify --deep --strict "$APP" || fail "코드 서명 검증에 실패했어요"
lipo -archs "$APP/Contents/MacOS/$APP_NAME"

SPARKLE_BIN="$DERIVED/SourcePackages/artifacts/sparkle/Sparkle/bin"
[[ -x "$SPARKLE_BIN/sign_update" ]] || fail "Sparkle 도구를 찾지 못했어요: $SPARKLE_BIN"

# 2. zip ----------------------------------------------------------------------
step "zip"
rm -rf "$OUTPUT_DIR"
mkdir -p "$OUTPUT_DIR"
ZIP="$OUTPUT_DIR/$ZIP_NAME"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
LENGTH="$(stat -f %z "$ZIP")"
echo "$ZIP ($LENGTH bytes)"

# 3. EdDSA 서명 ---------------------------------------------------------------
# 개인키는 명령줄 인자로 넘기지 않고(ps에 보여요) 표준 입력으로만 넘겨요.
sign() { # sign <파일> [sign_update 옵션...]
  local file="$1"; shift
  if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
    printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SPARKLE_BIN/sign_update" --ed-key-file - "$@" "$file"
  else
    "$SPARKLE_BIN/sign_update" "$@" "$file"
  fi
}

step "Sparkle EdDSA 서명"
if [[ -z "${SPARKLE_PRIVATE_KEY:-}" ]]; then
  if [[ "${CI:-}" == "true" ]]; then
    fail "SPARKLE_PRIVATE_KEY 시크릿이 없어요. GitHub repo Settings → Secrets and variables → Actions에 SPARKLE_PRIVATE_KEY를 등록하세요(README의 '릴리스' 참고)."
  fi
  echo "SPARKLE_PRIVATE_KEY가 없어서 로그인 키체인의 키로 서명해요."
fi
SIGNATURE="$(sign "$ZIP" -p)" || fail "sign_update로 서명하지 못했어요. 개인키가 올바른지 확인하세요."
[[ -n "$SIGNATURE" ]] || fail "서명 결과가 비어 있어요"

# 앱에 들어 있는 공개키로 다시 검증해요. 시크릿이 다른 키면 여기서 멈춰서, 아무도 설치 못 하는 업데이트가 나가지 않게 해요.
swift scripts/verify-ed-signature.swift "$PUBLIC_KEY" "$SIGNATURE" "$ZIP" \
  || fail "서명이 앱의 SUPublicEDKey와 맞지 않아요. SPARKLE_PRIVATE_KEY가 project.yml의 공개키와 짝인지 확인하세요."

# 4. appcast.xml --------------------------------------------------------------
step "appcast.xml"
xml_escape() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'; }
# 릴리스 노트 파일이 있으면 '- '로 시작하는 줄을 <li>로, 없으면 한 줄 설명을 <p>로 넣어요.
if [[ -n "${RELEASE_NOTES_FILE:-}" ]]; then
  [[ -f "$RELEASE_NOTES_FILE" ]] || fail "릴리스 노트 파일이 없어요: $RELEASE_NOTES_FILE"
  NOTES_HTML="<ul>$(sed -n 's/^- //p' "$RELEASE_NOTES_FILE" | xml_escape | sed 's|.*|<li>&</li>|' | tr -d '\n')</ul>"
else
  NOTES="${RELEASE_NOTES:-$(git log -1 --format=%s 2>/dev/null || echo "")}"
  NOTES="$(printf '%s\n' "$NOTES" | head -n 1)" # 커밋 메시지는 제목 줄만 써요.
  NOTES_HTML="<p>$(printf '%s' "$NOTES" | xml_escape)</p>"
fi
NOTES_HTML="${NOTES_HTML//]]>/]]&gt;}"
PUB_DATE="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
RELEASE_PAGE="https://github.com/${REPO_SLUG}/releases/tag/${TAG}"
APPCAST="$OUTPUT_DIR/appcast.xml"
cat > "$APPCAST" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>${APP_NAME}</title>
    <link>https://github.com/${REPO_SLUG}</link>
    <description>${APP_NAME} 업데이트</description>
    <language>ko</language>
    <item>
      <title>${MARKETING_VERSION} (${BUILD_NUMBER})</title>
      <pubDate>${PUB_DATE}</pubDate>
      <link>${RELEASE_PAGE}</link>
      <sparkle:version>${BUILD_NUMBER}</sparkle:version>
      <sparkle:shortVersionString>${MARKETING_VERSION}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>${MIN_SYSTEM}</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>${RELEASE_PAGE}</sparkle:fullReleaseNotesLink>
      <description><![CDATA[${NOTES_HTML}]]></description>
      <enclosure url="${DOWNLOAD_URL_BASE}/${ZIP_NAME}" length="${LENGTH}" type="application/octet-stream" sparkle:edSignature="${SIGNATURE}"/>
    </item>
  </channel>
</rss>
XML
xmllint --noout "$APPCAST" || fail "appcast.xml이 올바른 XML이 아니에요"
# 앱이 SURequireSignedFeed라서 피드 자체에도 서명을 넣어요(파일 안에 주석으로 들어가요).
sign "$APPCAST" || fail "appcast.xml에 서명하지 못했어요"
grep -q "sparkle-signatures" "$APPCAST" || fail "appcast.xml에 서명이 들어가지 않았어요"

cat > "$OUTPUT_DIR/release.env" <<ENV
TAG=${TAG}
VERSION=${MARKETING_VERSION}
BUILD=${BUILD_NUMBER}
ZIP=${ZIP}
APPCAST=${APPCAST}
ENV

step "완료"
ls -l "$OUTPUT_DIR"
