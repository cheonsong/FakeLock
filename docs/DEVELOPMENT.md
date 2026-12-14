# FakeLock 개발 노트

사용자용 설명은 [README](../README.md)에 있어요. 이 문서는 빌드·릴리스·구현 메모예요.

## 빌드

필요한 것: Xcode(macOS 13 SDK 이상), [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

```sh
scripts/build.sh Debug     # → build/Build/Products/Debug/FakeLock.app
scripts/build.sh Release   # → build/Build/Products/Release/FakeLock.app
```

`project.yml`에서 `FakeLock.xcodeproj`를 만들어 `xcodebuild`로 빌드해요. xcodeproj는 커밋하지 않아요.
서명은 ad-hoc(`-`)이에요.

## 실행

```sh
open build/Build/Products/Release/FakeLock.app
```

- 메뉴바 자물쇠 아이콘 → **지금 잠그기**, 또는 전역 단축키(기본 **⌃⌥⌘L**, 메뉴에 지금 단축키가 보여요)
- 해제: Touch ID(잠금 화면이 뜨면 자동으로 시도) 또는 로그인 암호 입력 후 Return
- 메뉴 → **설정…**(⌘,) · **업데이트 확인…** · **로그인 시 실행** (`SMAppService.mainApp`). 앱을 `/Applications`에 두고 켜는 게 좋아요.

### 개발 중 테스트 (DEBUG 빌드 전용)

진짜 화면을 덮으니 **반드시 DEBUG 빌드 + 최대 잠금 시간**으로 테스트해요.

```sh
open -n build/Build/Products/Debug/FakeLock.app --args -debugMaxLockSeconds 30 -debugLockOnLaunch YES
```

| 기능 | 설명 |
|---|---|
| 비상 해제 ⌃⌥⌘⇧U | Carbon 전역 단축키 + 앱 안 키 모니터 두 군데서 받아요 |
| 최대 잠금 시간 | 기본 30초. 메뉴 DEBUG → 최대 잠금 시간(끔/15초/30초/1분/5분) 또는 `-debugMaxLockSeconds N` |
| `-debugLockOnLaunch YES` | 실행하자마자 잠가요 |
| `-debugSelfTestPassword <문자열>` | 잠근 지 2초 뒤 그 문자열을 암호로 제출해요. 키 입력을 흉내 내지 않고 검증 경로를 태우는 용도예요 |
| `-debugOpenSettings YES` | 실행하자마자 설정 창을 열어요 |
| `-debugRecordShortcut ctrl+opt+cmd+k` | 설정 창을 열고 녹화를 시작한 뒤, 키 이벤트 대신 그 조합을 녹화 처리 함수에 직접 넘겨요. 저장·재등록·충돌 처리를 그대로 타요 |
| `-debugFireLockHotKey YES` | 3초 뒤 지금 등록된 잠금 단축키의 Carbon 핫키 이벤트를 앱 안에서만 보내요(`SendEventToEventTarget`). 다른 앱으로 키가 새지 않아요 |
| `-backgroundMode image -backgroundImagePath <경로>` 등 | 설정 값(`UserDefaults`)을 실행 인자로 덮어써서 배경을 바꿔 볼 수 있어요. `backgroundMode`(desktop/image/color), `backgroundColor`(`#RRGGBB`), `backgroundBlurRadius` |
| 업데이트 | DEBUG 빌드는 빌드 번호가 1이라 백그라운드 자동 확인을 하지 않아요. 메뉴에서 직접 누를 때만 확인해요 |
| 로그 | `$TMPDIR/FakeLock-debug.log` (포커스 상태, 인증 결과) |

화면 오른쪽 아래에 남은 시간이 보여요. 이 코드는 전부 `#if DEBUG` 안에 있어서 Release 바이너리에는 들어가지 않아요.

## 다국어

개발 언어는 영어, 번역은 한국어예요. 문구는 `FakeLock/Localizable.xcstrings`(String Catalog) 한 곳에 모여 있고, 앱은 macOS 언어 설정을 따라요(앱 안 언어 선택은 없어요).

- 새 문구는 코드에 영어로 써요. AppKit은 `String(localized: "Lock Now")`, SwiftUI는 `Text("…")`·`Button("…")`처럼 리터럴을 그대로 넘기면 돼요. 그다음 `Localizable.xcstrings`에 같은 키로 `ko` 번역을 넣어요(Xcode에서 빌드하면 새 키가 카탈로그에 자동으로 추가돼요). `#if DEBUG` 안 문구는 번역하지 않아요.
- 언어별 확인은 실행 인자로 해요: `open -n build/Build/Products/Debug/FakeLock.app --args -AppleLanguages '(en)'` (한국어는 `'(ko)'`). 날짜·시계도 이 언어를 따라요.

## 자동 업데이트 (Sparkle 2)

- 메뉴 → **업데이트 확인…** 또는 설정의 **지금 확인…**. 자동 확인을 켜 두면 하루에 한 번 백그라운드로 확인해요.
- 피드: `SUFeedURL = https://github.com/cheonsong/FakeLock/releases/latest/download/appcast.xml`

**피드를 GitHub Release asset으로 둔 이유.** GitHub는 `releases/latest/download/<파일>`을 가장 최근 정식 릴리스의 첨부 파일로 리다이렉트해 줘요.
그래서 릴리스마다 zip과 appcast.xml을 같이 올리기만 하면 피드가 자동으로 새 버전을 가리켜요.
GitHub Pages는 gh-pages 브랜치나 Pages 배포를 따로 관리해야 하고, 릴리스와 피드가 따로 움직여서 둘이 어긋날 수 있어요.
대신 피드에는 최신 버전 하나만 있어요(릴리스 노트 링크는 GitHub Release 페이지). 초안·프리릴리스는 `latest`에 잡히지 않으니 정식 릴리스로 올려야 해요.

### ad-hoc 서명에서의 검증

Developer ID가 없어 앱은 ad-hoc 서명이에요. ad-hoc 서명은 빌드마다 바뀌어서 "이전 앱과 같은 서명자인지"를 증명하지 못해요.
Sparkle 2의 검증 규칙(`SUUpdateValidator`)은 **EdDSA 서명이 맞거나, 코드 서명이 이전 앱과 같거나** 둘 중 하나면 통과예요.
EdDSA가 맞으면 새 앱의 코드 서명은 "유효한지"만 보고 서명자가 같은지는 보지 않아서, ad-hoc 앱도 업데이트를 받을 수 있어요.

그래서 EdDSA 키가 유일한 신뢰 근거예요. Info.plist에 다음을 넣어 두었어요.

| 키 | 값 | 이유 |
|---|---|---|
| `SUPublicEDKey` | `eluwCQJr…HXdw=` | 업데이트 zip의 EdDSA 서명 검증 |
| `SUVerifyUpdateBeforeExtraction` | `YES` | 압축을 풀기 전에 EdDSA부터 확인해요. EdDSA가 틀리면 코드 서명으로 대신 통과하는 경로(키 교체용)를 쓰지 않아요 |
| `SURequireSignedFeed` | `YES` | appcast.xml 자체도 EdDSA 서명이 있어야 받아들여요 |

로컬에서 빌드 7 앱이 빌드 8 업데이트(둘 다 ad-hoc)를 받아 종료 시 설치하는 것까지 확인했어요.
개인키를 잃어버리면 이미 설치된 앱은 더 이상 업데이트를 받을 수 없어요(새로 내려받아 설치해야 해요). 개인키는 키체인과 GitHub 시크릿 두 곳에만 둬요.

## 릴리스

main에 코드가 바뀐 커밋을 푸시하면 [`.github/workflows/release.yml`](../.github/workflows/release.yml)이 macOS 러너에서 자동으로 릴리스해요.
README·`docs/`·LICENSE만 바뀐 푸시는 건너뛰어요. Actions 탭에서 수동 실행(workflow_dispatch)도 돼요.

1. 버전 계산: [`scripts/next-version.sh`](../scripts/next-version.sh)가 지난 `vX.Y.Z` 태그 이후 커밋으로 다음 버전과 릴리스 노트를 만들어요(아래 '버전 규칙')
2. `xcodegen` + Release 빌드(유니버설, ad-hoc 서명) → `ditto -c -k --keepParent`로 `FakeLock-X.Y.Z.zip`
3. Sparkle `sign_update`로 zip 서명 → 앱의 `SUPublicEDKey`로 다시 검증 → `appcast.xml` 작성 후 피드도 서명
4. `vX.Y.Z` 태그로 GitHub Release(제목 `FakeLock X.Y.Z`)를 만들고 zip과 `appcast.xml`을 첨부(`GITHUB_TOKEN`, `contents: write`)

빌드·서명·appcast는 [`scripts/release.sh`](../scripts/release.sh) 하나로 되어 있어서 로컬에서도 똑같이 돌릴 수 있어요.

```sh
scripts/release.sh 42 1.2.3                                   # 키체인의 Sparkle 키로 서명 → dist/
SPARKLE_PRIVATE_KEY="$(cat key.txt)" scripts/release.sh 42 1.2.3   # CI처럼 키를 직접 넘겨서
```

### 버전 규칙

버전은 두 가지예요.

| 값 | 무엇 | 정하는 방법 |
|---|---|---|
| `CFBundleShortVersionString` | 사람이 보는 버전 `X.Y.Z`. 태그·Release 이름, appcast의 `sparkle:shortVersionString` | 지난 `vX.Y.Z` 태그 이후 커밋 접두사로 올려요 |
| `CFBundleVersion` | Sparkle이 "더 새 버전인가"를 비교하는 빌드 번호. appcast의 `sparkle:version` | `github.run_number`. 항상 늘어나는 정수라 따로 관리하지 않아요 |

커밋 접두사([Conventional Commits](https://www.conventionalcommits.org/))에 따라 지난 릴리스 이후 커밋 중 가장 큰 쪽으로 올려요.

| 커밋 | 올리는 자리 | 예 (1.4.2에서) |
|---|---|---|
| `feat!:` · `fix(ui)!:`처럼 `!`가 붙거나, 본문에 `BREAKING CHANGE:` 줄 | major | 2.0.0 |
| `feat:` | minor | 1.5.0 |
| 그 외(`fix` · `perf` · `refactor` · `chore` · `ci` · `docs` · 접두사 없음) | patch | 1.4.3 |

- `vX.Y.Z` 태그가 하나도 없을 땐 1.0.0을 기준으로 하고, 옛 형식 태그(`v1.0-3`) 이후 커밋만 봐요. 그래서 첫 SemVer 릴리스는 v1.0.1이에요.
- `project.yml`의 `MARKETING_VERSION`은 로컬 빌드의 기본값일 뿐이고 릴리스에는 쓰지 않아요.
- 릴리스는 `concurrency: release`로 한 번에 하나만 돌아요. 같은 태그가 이미 있으면 실패해요.

**직접 정하기.** Actions → Release → **Run workflow**에서 `bump`(`patch` · `minor` · `major`)나 `version`(`X.Y.Z`, 지난 릴리스보다 커야 해요)을 고르면 돼요. `version`이 `bump`보다 우선이에요.

**미리 보기·테스트.** 계산만 해 보고 싶으면 로컬에서 돌려 봐요.

```sh
scripts/next-version.sh --notes /dev/stdout   # 다음 버전과 릴리스 노트
scripts/test-next-version.sh                  # 커밋 메시지 케이스 테스트(CI에서도 먼저 돌아요)
```

### 서명 키와 시크릿 등록 (처음 한 번)

EdDSA 키는 Sparkle의 `generate_keys`로 만들어요. 개인키는 **로그인 키체인**(계정 `ed25519`)에 저장되고, 공개키만 `project.yml`의 `SUPublicEDKey`에 들어가요.
**개인키는 절대 커밋하지 않아요.**

```sh
scripts/build.sh Release   # Sparkle 패키지를 받아 둬요
BIN=build/SourcePackages/artifacts/sparkle/Sparkle/bin
$BIN/generate_keys -p                      # 공개키 확인 (project.yml의 SUPublicEDKey와 같아야 해요)
$BIN/generate_keys -x ~/sparkle_private_key.txt   # CI용으로 개인키 내보내기
```

1. GitHub 저장소 **Settings → Secrets and variables → Actions → New repository secret**
2. Name: `SPARKLE_PRIVATE_KEY`, Secret: 내보낸 파일의 내용(한 줄) 그대로
3. 등록했으면 내보낸 파일은 지워요: `rm ~/sparkle_private_key.txt`

시크릿이 없으면 워크플로는 서명 단계에서 `SPARKLE_PRIVATE_KEY 시크릿이 없어요` 에러로 멈춰요.
시크릿이 공개키와 짝이 아니어도 업로드 전에 멈춰요.

## 동작 방식

| 항목 | 구현 |
|---|---|
| 화면 덮기 | `NSScreen`마다 borderless `NSWindow`, `level = CGShieldingWindowLevel()`, `canJoinAllSpaces · stationary · fullScreenAuxiliary`. `didChangeScreenParametersNotification`에서 창을 다시 깔아요 |
| 키오스크 | 잠금 중 `presentationOptions = hideDock, hideMenuBar, disableProcessSwitching, disableForceQuit, disableSessionTermination, disableHideApplication, disableAppleMenu`, 해제 시 원래 값으로 |
| 포커스 | `NSApp.activate(ignoringOtherApps:)`로 강제로 앞으로 가져오고, 잠금 창이 key window가 될 때까지 확인해요(아래 참고) |
| 잠자기 방지 | `IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep)`, 해제 시 release |
| 배경 | 설정에 따라 `NSWorkspace.desktopImageURL(for:)` 또는 고른 이미지를 화면에 꽉 차게 잘라 Core Image로 가우시안 블러(반경은 화면 포인트 기준), 단색은 그 색으로 채워요 |
| 시계·날짜 | 상단 가운데, 시스템 로캘 형식(12/24시간 자동) |
| 프로필 | OpenDirectory `JPEGPhoto`/`Picture` → Collaboration `CBUserIdentity.image`(CSIdentity 래퍼) → 없으면 이니셜 원 |
| 암호 검증 | `ODSession.default()` → `kODNodeTypeAuthentication` 노드 → `kODRecordTypeUsers`/`NSUserName()` 레코드의 `verifyPassword`. 틀리면 입력칸이 흔들려요 |
| 전역 단축키 | Carbon `RegisterEventHotKey` (손쉬운 사용 권한 불필요). 설정에서 바꾸면 즉시 다시 등록 |
| 자동 업데이트 | Sparkle 2(SPM, `SPUStandardUpdaterController`). 위 [자동 업데이트](#자동-업데이트-sparkle-2) 참고 |

### Touch ID: `LAAuthenticationView`를 창 안에 넣는 방식

`LAContext.evaluatePolicy`가 띄우는 시스템 팝업은 shielding 레벨 창 아래에 깔려 보이지 않아요.
그래서 `LocalAuthenticationEmbeddedUI`의 `LAAuthenticationView(context:)`를 잠금 화면의 이름 아래에 넣고
같은 컨텍스트로 `evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics)`를 불러요.
뷰가 컨텍스트에 붙어 있으면 시스템 팝업 없이 그 뷰 안에 지문 아이콘이 나오고 인식을 기다려요.

- 생체 인증을 쓸 수 없으면(Touch ID 없음, 덮개 닫고 외장 모니터만 쓰는 경우 등) 지문 아이콘 없이 암호 입력만 보여요.
- 실패·잠김·취소되면 지문 아이콘을 숨기고 암호 입력으로 넘어가요.

