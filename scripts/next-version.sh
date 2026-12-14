#!/bin/bash
# 다음 릴리스 버전(SemVer)을 계산하고 릴리스 노트를 만들어요.
#
# 사용법: scripts/next-version.sh [--bump auto|patch|minor|major] [--version X.Y.Z] [--notes 파일] [--ref 커밋]
#
#   --bump     auto(기본)는 지난 릴리스 이후 커밋의 Conventional Commit 종류로 정해요.
#                - `type!:` 또는 본문의 `BREAKING CHANGE:` → major
#                - `feat:`                                → minor
#                - 그 외(fix, perf, refactor, chore, ci, docs …) → patch
#   --version  버전을 직접 지정해요(--bump보다 우선). 지난 SemVer 태그보다 커야 해요.
#   --notes    릴리스 노트(Markdown)를 쓸 파일
#   --ref      기준 커밋. 기본값 HEAD
#
# 환경 변수
#   BASE_VERSION  SemVer 태그(vX.Y.Z)가 하나도 없을 때의 기준 버전. 기본값 1.0.0
#
# 지난 릴리스: --ref에서 닿는 가장 높은 vX.Y.Z 태그. 없으면 BASE_VERSION을 기준으로 하고,
# 커밋 범위는 가장 가까운 v* 태그(옛 형식 v1.0-3 등) 이후, 그것도 없으면 전체 이력이에요.
#
# 출력(표준 출력, GITHUB_OUTPUT에 그대로 붙일 수 있어요)
#   version=X.Y.Z  tag=vX.Y.Z  bump=<major|minor|patch|manual>  previous_tag=<지난 태그 또는 빈 값>
set -euo pipefail

BUMP="auto"
VERSION_INPUT=""
NOTES_FILE=""
REF="HEAD"
BASE_VERSION="${BASE_VERSION:-1.0.0}"

fail() { echo "::error::$*" >&2; echo "error: $*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --bump) BUMP="${2:-}"; shift 2 ;;
    --version) VERSION_INPUT="${2:-}"; shift 2 ;;
    --notes) NOTES_FILE="${2:-}"; shift 2 ;;
    --ref) REF="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
    *) fail "알 수 없는 인자예요: $1" ;;
  esac
done

SEMVER_RE='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
case "$BUMP" in auto|patch|minor|major) ;; *) fail "--bump는 auto|patch|minor|major 중 하나예요: $BUMP" ;; esac
[[ "$BASE_VERSION" =~ $SEMVER_RE ]] || fail "BASE_VERSION이 X.Y.Z 꼴이 아니에요: $BASE_VERSION"
VERSION_INPUT="${VERSION_INPUT#v}"
[[ -z "$VERSION_INPUT" || "$VERSION_INPUT" =~ $SEMVER_RE ]] || fail "--version은 X.Y.Z 꼴이어야 해요: $VERSION_INPUT"
git rev-parse -q --verify "$REF^{commit}" >/dev/null || fail "커밋을 찾지 못했어요: $REF"

# 1. 지난 릴리스 -------------------------------------------------------------
LAST_SEMVER_TAG="$(
  git tag --merged "$REF" --list 'v*' \
    | grep -E '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' \
    | sed 's/^v//' | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1 || true
)"
if [[ -n "$LAST_SEMVER_TAG" ]]; then
  CURRENT="$LAST_SEMVER_TAG"
  PREVIOUS_TAG="v$LAST_SEMVER_TAG"
else
  CURRENT="$BASE_VERSION"
  PREVIOUS_TAG="$(git describe --tags --abbrev=0 --match 'v*' "$REF" 2>/dev/null || true)"
fi
IFS=. read -r MAJOR MINOR PATCH <<<"$CURRENT"

if [[ -n "$PREVIOUS_TAG" ]]; then RANGE="$PREVIOUS_TAG..$REF"; else RANGE="$REF"; fi

# 2. 커밋 분류 ---------------------------------------------------------------
# 각 커밋: 제목(%s)과 본문(%b)을 \x1f로, 커밋끼리는 \x1e로 나눠요.
BREAKING=() FEATURES=() FIXES=() OTHERS=()
LEVEL=0 # 0 없음, 1 patch, 2 minor, 3 major
CONVENTIONAL_RE='^([A-Za-z]+)(\([^)]*\))?(!)?:[[:space:]]*(.*)$'
while IFS= read -r -d $'\x1e' record; do
  record="${record#$'\n'}"
  [[ -z "$record" ]] && continue
  subject="${record%%$'\x1f'*}"
  body="${record#*$'\x1f'}"
  type="" bang="" desc="$subject"
  if [[ "$subject" =~ $CONVENTIONAL_RE ]]; then
    type="$(printf '%s' "${BASH_REMATCH[1]}" | tr '[:upper:]' '[:lower:]')"
    bang="${BASH_REMATCH[3]}"
  fi
  if [[ -n "$bang" ]] || grep -Eq '^BREAKING[ -]CHANGE:' <<<"$body"; then
    BREAKING+=("$desc"); (( LEVEL < 3 )) && LEVEL=3
  elif [[ "$type" == "feat" ]]; then
    FEATURES+=("$desc"); (( LEVEL < 2 )) && LEVEL=2
  elif [[ "$type" == "fix" ]]; then
    FIXES+=("$desc"); (( LEVEL < 1 )) && LEVEL=1
  else
    OTHERS+=("$desc"); (( LEVEL < 1 )) && LEVEL=1
  fi
done < <(git log --no-merges --format='%s%x1f%b%x1e' "$RANGE")

# 3. 다음 버전 ---------------------------------------------------------------
version_gt() { # version_gt A B → A > B
  local a1 a2 a3 b1 b2 b3
  IFS=. read -r a1 a2 a3 <<<"$1"; IFS=. read -r b1 b2 b3 <<<"$2"
  (( a1 != b1 )) && { (( a1 > b1 )); return; }
  (( a2 != b2 )) && { (( a2 > b2 )); return; }
  (( a3 > b3 ))
}

if [[ -n "$VERSION_INPUT" ]]; then
  NEXT="$VERSION_INPUT"; KIND="manual"
  if [[ -n "$LAST_SEMVER_TAG" ]] && ! version_gt "$NEXT" "$LAST_SEMVER_TAG"; then
    fail "지정한 버전 $NEXT 이 지난 릴리스 $LAST_SEMVER_TAG 보다 커야 해요"
  fi
else
  if [[ "$BUMP" == "auto" ]]; then
    case "$LEVEL" in
      3) KIND="major" ;; 2) KIND="minor" ;; 1) KIND="patch" ;;
      *) fail "${PREVIOUS_TAG:-처음} 이후 새 커밋이 없어요. 같은 코드로 다시 내려면 --bump나 --version을 지정하세요." ;;
    esac
  else
    KIND="$BUMP"
  fi
  case "$KIND" in
    major) NEXT="$((MAJOR + 1)).0.0" ;;
    minor) NEXT="$MAJOR.$((MINOR + 1)).0" ;;
    patch) NEXT="$MAJOR.$MINOR.$((PATCH + 1))" ;;
  esac
fi

TAG="v$NEXT"
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
  fail "태그 $TAG 이 이미 있어요"
fi

# 4. 릴리스 노트 -------------------------------------------------------------
if [[ -n "$NOTES_FILE" ]]; then
  section() { # section <제목> <항목...>
    local title="$1"; shift
    [[ $# -eq 0 ]] && return 0
    printf '### %s\n\n' "$title"
    printf -- '- %s\n' "$@"
    printf '\n'
  }
  {
    section "Breaking changes" ${BREAKING[@]+"${BREAKING[@]}"}
    section "Features" ${FEATURES[@]+"${FEATURES[@]}"}
    section "Fixes" ${FIXES[@]+"${FIXES[@]}"}
    section "Other changes" ${OTHERS[@]+"${OTHERS[@]}"}
    if [[ -n "$PREVIOUS_TAG" ]]; then
      printf '**Full changelog**: https://github.com/cheonsong/FakeLock/compare/%s...%s\n' "$PREVIOUS_TAG" "$TAG"
    fi
  } >"$NOTES_FILE"
fi

echo "version=$NEXT"
echo "tag=$TAG"
echo "bump=$KIND"
echo "previous_tag=$PREVIOUS_TAG"
