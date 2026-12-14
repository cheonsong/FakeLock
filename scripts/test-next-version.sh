#!/bin/bash
# scripts/next-version.sh 테스트. 임시 git 저장소에 커밋·태그를 만들어 가며 결과 버전을 확인해요.
# 사용법: scripts/test-next-version.sh
set -euo pipefail
SCRIPT="$(cd "$(dirname "$0")" && pwd)/next-version.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

PASS=0 FAIL=0
g() { git -C "$REPO" -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }
new_repo() { REPO="$WORK/repo$RANDOM$RANDOM"; git init -q "$REPO"; }
commit() { g commit -q --allow-empty -m "$1" ${2:+-m "$2"}; }
run() { (cd "$REPO" && "$SCRIPT" "$@"); }
check() { # check <이름> <기대 version> [next-version 인자...]
  local name="$1" expected="$2"; shift 2
  local out actual
  out="$(run "$@" 2>&1)" || { echo "✗ $name: 실패했어요 → $out"; FAIL=$((FAIL + 1)); return; }
  actual="$(sed -n 's/^version=//p' <<<"$out")"
  if [[ "$actual" == "$expected" ]]; then echo "✓ $name → $actual"; PASS=$((PASS + 1))
  else echo "✗ $name: 기대 $expected, 실제 $actual"; FAIL=$((FAIL + 1)); fi
}
check_fails() { # check_fails <이름> [next-version 인자...]
  local name="$1"; shift
  if out="$(run "$@" 2>&1)"; then echo "✗ $name: 실패해야 하는데 성공했어요 → $out"; FAIL=$((FAIL + 1))
  else echo "✓ $name (실패)"; PASS=$((PASS + 1)); fi
}

# 태그 없음: 기준 1.0.0, 전체 이력
new_repo; commit "chore: init"
check "태그 없음 + chore → patch" 1.0.1
commit "feat: 메뉴바 앱"
check "태그 없음 + feat → minor" 1.1.0
BASE_VERSION=2.3.4 check "BASE_VERSION 바꾸기" 2.4.0

# 옛 형식 태그(v1.0-3)만 있음: 그 이후 커밋만 봐요
g tag v1.0-3
commit "ci: SemVer 릴리스"
check "옛 태그 이후 ci → 1.0.1" 1.0.1
commit "docs: README"
check "ci + docs → patch" 1.0.1
g tag v1.0.1

# SemVer 태그 기준
commit "fix: 잠금 해제 버그"
check "fix → patch" 1.0.2
commit "perf: 빠르게"
commit "refactor(ui): 정리"
check "perf + refactor → patch" 1.0.2
commit "feat(settings): 단축키"
check "feat(scope) → minor" 1.1.0
commit "Feat: 대문자 종류"
check "대문자 Feat → minor" 1.1.0
commit "그냥 메시지"
check "Conventional 아님 + feat → minor" 1.1.0
commit "fix!: 설정 형식 변경"
check "type! → major" 2.0.0
g tag v2.0.0
commit "refactor(core)!: API 정리"
check "type(scope)! → major" 3.0.0
g tag v3.0.0
commit "feat: 새 기능" "본문 설명

BREAKING CHANGE: 설정 파일을 새로 만들어야 해요"
check "본문 BREAKING CHANGE → major" 4.0.0
g tag v4.0.0
commit "chore: x" "BREAKING-CHANGE: 하이픈 형식"
check "본문 BREAKING-CHANGE → major" 5.0.0
g tag v5.0.0
commit "docs: 본문에 BREAKING CHANGE라는 말이 줄 중간에만" "이건 BREAKING CHANGE: 가 아니에요"
check "줄 중간 BREAKING CHANGE는 무시 → patch" 5.0.1
commit "feat:콜론 뒤 공백 없음"
check "공백 없는 feat: → minor" 5.1.0

# 수동 지정
check "--bump patch (feat 있어도)" 5.0.1 --bump patch
check "--bump major" 6.0.0 --bump major
check "--bump minor" 5.1.0 --bump minor
check "--version 7.2.0" 7.2.0 --version 7.2.0
check "--version v7.2.1 (v 접두사)" 7.2.1 --version v7.2.1
check_fails "--version이 지난 태그보다 작음" --version 4.9.9
check_fails "--version이 지난 태그와 같음" --version 5.0.0
check_fails "--version 형식 오류" --version 5.1
check_fails "--bump 값 오류" --bump huge

# 태그 정렬: 사전순이 아니라 숫자순
g tag v5.10.0 "$(g rev-parse HEAD~1)"
g tag v5.9.0 "$(g rev-parse HEAD~2)"
check "v5.10.0 > v5.9.0" 5.11.0

# 새 커밋 없음
g tag v5.11.0
check_fails "새 커밋 없음 + auto"
check "새 커밋 없음 + --bump patch" 5.11.1 --bump patch

# 이미 있는 태그(다른 브랜치에 먼저 만들어진 경우)
g checkout -q -b other; commit "fix: 다른 곳"; g tag v5.11.1; g checkout -q -
check_fails "만들 태그가 이미 있음" --bump patch

# 머지 커밋은 건너뛰고, 다른 브랜치의 태그는 보지 않아요
new_repo; commit "chore: init"; g tag v1.2.3
g checkout -q -b side; commit "feat: 옆 브랜치"; g tag v9.0.0
g checkout -q -; commit "fix: 메인"
check "다른 브랜치 태그 무시" 1.2.4

# 릴리스 노트
new_repo; commit "chore: init"; g tag v1.0.0
commit "feat: 기능 A"; commit "fix: 버그 B"; commit "ci: 워크플로"; commit "feat!: 큰 변경"
run --notes "$WORK/notes.md" >/dev/null
for want in "### Breaking changes" "- feat!: 큰 변경" "### Features" "- feat: 기능 A" "### Fixes" "- fix: 버그 B" \
  "### Other changes" "- ci: 워크플로" "compare/v1.0.0...v2.0.0"; do
  if grep -qF -- "$want" "$WORK/notes.md"; then PASS=$((PASS + 1))
  else echo "✗ 릴리스 노트에 '$want' 없음"; cat "$WORK/notes.md"; FAIL=$((FAIL + 1)); fi
done
echo "✓ 릴리스 노트 섹션"

echo
echo "통과 $PASS · 실패 $FAIL"
[[ $FAIL -eq 0 ]]
