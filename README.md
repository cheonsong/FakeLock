# FakeLock

진짜로 잠그지 않고 **잠긴 것처럼 보이게만** 하는 macOS 메뉴바 앱이에요.
모든 화면을 잠금화면 모양으로 덮고, Mac 로그인 암호나 Touch ID로 풀어요.

![잠금 화면](docs/lock-screen.png)

> [!WARNING]
> FakeLock은 **보안 장치가 아니에요.** 세션은 열린 채로 있고, 전원 버튼으로 강제 재부팅하거나 SSH·화면 공유로 들어오면 그대로 접근할 수 있어요.
> 자리를 비울 땐 진짜 잠금(⌃⌘Q)을 쓰세요.

## 왜 만들었나

진짜 잠금이나 잠자기와 달리, 화면만 가리고 Mac은 그대로 깨어 있어요.
빌드·다운로드·에이전트 작업처럼 오래 걸리는 일을 계속 돌리면서 화면은 잠긴 것처럼 보이게 하고 싶을 때 써요.

## 기능

- **모든 디스플레이 덮기**: 모니터를 꽂거나 빼도 따라가요. 모든 Space에 떠 있어요.
- **진짜 잠금화면 같은 모양**: 흐린 배경화면, 큰 시계와 날짜, 프로필 사진(없으면 이니셜), 사용자 이름.
- **Mac 로그인 암호로 해제**: OpenDirectory로 실제 로그인 암호를 확인해요. 틀리면 입력칸이 흔들려요.
- **Touch ID로 해제**: 잠금화면이 뜨면 바로 지문 인식을 기다려요. 시스템 팝업 없이 화면 안에서 인식해요.
- **키오스크 모드**: 잠금 중엔 Dock·메뉴바를 숨기고 ⌘Tab, 강제 종료(⌥⌘⎋), 로그아웃을 막아요.
- **잠자기 방지**: 잠금 중엔 디스플레이가 꺼지지 않아요.
- **메뉴바 앱**: Dock 아이콘 없이 메뉴바에만 있어요. 전역 단축키(기본 **⌃⌥⌘L**)로 바로 잠가요. 로그인 시 자동 실행도 켤 수 있어요.
- **설정**: 잠금 단축키를 직접 녹화해서 바꾸고, 배경을 현재 바탕화면·이미지 파일·단색 중에서 고르고 흐림 강도를 조절해요.
- **자동 업데이트**: Sparkle 2로 새 릴리스를 확인하고 설치해요.

요구 사항: macOS 13 Ventura 이상. Touch ID는 Touch ID가 있는 Mac이나 Magic Keyboard에서 동작해요.

## 설치

[Releases](https://github.com/cheonsong/FakeLock/releases/latest)에서 `FakeLock-<버전>-<빌드>.zip`을 받아 풀고 `FakeLock.app`을 `/Applications`로 옮겨요.
그다음부터는 앱이 스스로 업데이트해요.

Developer ID 서명·공증이 없는 ad-hoc 서명 앱이라 처음 열 때 Gatekeeper가 막아요.

- **시스템 설정 → 개인정보 보호 및 보안**에서 **그래도 열기**를 누르거나,
- 터미널에서 격리 속성을 지워요: `xattr -dr com.apple.quarantine /Applications/FakeLock.app`

> [!IMPORTANT]
> 꼭 `/Applications`(또는 다운로드 폴더가 아닌 곳)로 **옮긴 다음** 실행하세요. 격리된 앱을 다운로드 폴더에서 바로 열면
> macOS가 임시 위치에서 실행(App Translocation)해서 Sparkle이 업데이트를 설치하지 못해요.

### 소스에서 빌드

```sh
brew install xcodegen
git clone https://github.com/cheonsong/FakeLock.git
cd FakeLock
scripts/build.sh Release
cp -R build/Build/Products/Release/FakeLock.app /Applications/
open /Applications/FakeLock.app
```

빌드한 앱은 ad-hoc 서명이라 다른 Mac으로 옮기면 Gatekeeper가 막을 수 있어요. 위의 **그래도 열기**나 `xattr`로 풀어요.

> [!TIP]
> 처음엔 Debug 빌드로 먼저 써 보세요. 30초 뒤 자동 해제와 비상 해제 단축키(⌃⌥⌘⇧U)가 있어서, 무언가 잘못돼도 화면에 갇히지 않아요. Release 빌드에는 이 둘이 없어요.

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

## 설정

![설정 창](docs/settings.png)

메뉴 → **설정…**(⌘,). 값은 `UserDefaults`(`com.sonny.FakeLock`)에 저장돼요.

| 항목 | 설명 |
|---|---|
| 잠금 단축키 | 버튼을 누르면 **단축키 입력…** 상태가 되고, 다음에 누른 조합을 저장해요. Esc는 취소, ⌫ 또는 ⓧ는 지우기(메뉴로만 잠가요), **기본값**은 ⌃⌥⌘L. ⌃·⌥·⌘ 중 하나는 꼭 들어가야 해요 |
| 배경 | **현재 바탕화면**(기본) · **이미지 파일**(`NSOpenPanel`로 고르고 경로만 저장해요. 파일이 사라지면 현재 바탕화면으로 돌아가요) · **단색**(색 선택) |
| 흐림 | 0(흐림 없음)~60. 단색일 땐 숨겨요. 아래 미리보기가 실제 잠금화면과 같은 처리로 그려져요 |
| 자동으로 업데이트 확인 | Sparkle의 `automaticallyChecksForUpdates`. 기본 켬(하루 한 번) |

| 이미지 파일 | 단색 |
|---|---|
| ![이미지 배경](docs/lock-image.png) | ![단색 배경](docs/lock-color.png) |

단축키 녹화는 앱 안 로컬 이벤트 모니터(`NSEvent.addLocalMonitorForEvents`)로만 받아서 손쉬운 사용 권한이 필요 없어요.
녹화하는 동안엔 지금 단축키를 잠시 풀어 둬서, 같은 조합을 눌러도 잠기지 않고 녹화돼요.
저장하면 Carbon `RegisterEventHotKey`를 바로 다시 등록하고, 실패하면 이전 단축키로 되돌린 뒤 이유를 보여 줘요.

- macOS 시스템 단축키(키보드 설정의 Spotlight·스크린샷 등, `CopySymbolicHotKeys`)와 겹치면 거절해요.
- FakeLock 안에서 이미 쓰는 조합(`eventHotKeyExistsErr`)도 거절해요.
- **다른 앱**이 Carbon으로 먼저 등록한 조합은 macOS가 알려 주지 않아서(등록은 성공해요) 미리 막지 못해요.
  눌러도 안 잠기면 다른 조합으로 바꿔 보세요.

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

main에 코드가 바뀐 커밋을 푸시하면 [`.github/workflows/release.yml`](.github/workflows/release.yml)이 macOS 러너에서 자동으로 릴리스해요.
README·`docs/`·LICENSE만 바뀐 푸시는 건너뛰어요. Actions 탭에서 수동 실행(workflow_dispatch)도 돼요.

1. 버전: `MARKETING_VERSION`은 `project.yml` 값, `CURRENT_PROJECT_VERSION`(Sparkle이 비교하는 빌드 번호)은 `github.run_number`
2. `xcodegen` + Release 빌드(유니버설, ad-hoc 서명) → `ditto -c -k --keepParent`로 zip
3. Sparkle `sign_update`로 zip 서명 → 앱의 `SUPublicEDKey`로 다시 검증 → `appcast.xml` 작성 후 피드도 서명
4. `v<버전>-<빌드>` 태그로 GitHub Release를 만들고 zip과 `appcast.xml`을 첨부(`GITHUB_TOKEN`, `contents: write`)

빌드·서명·appcast는 [`scripts/release.sh`](scripts/release.sh) 하나로 되어 있어서 로컬에서도 똑같이 돌릴 수 있어요.

```sh
scripts/release.sh 42                                   # 키체인의 Sparkle 키로 서명 → dist/
SPARKLE_PRIVATE_KEY="$(cat key.txt)" scripts/release.sh 42   # CI처럼 키를 직접 넘겨서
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

## 한계

- 진짜 잠금이 아니에요. 다른 사용자 세션, SSH, 화면 공유 등은 그대로예요.
- Mission Control 제스처, 핫 코너, 전원 버튼, ⌃⌘Q(진짜 잠금)는 막지 않아요. 창이 모든 Space에 있어서 화면은 계속 덮여 있어요.
- 잠금 중 키 입력이 다른 앱으로 새지 않으려면 FakeLock이 활성 앱이어야 해요. macOS 14+의 `NSApp.activate()`는 협조적 활성화라서
  다른 앱이 앞에 있으면 포커스를 못 가져와요. 그래서 deprecated인 `activate(ignoringOtherApps: true)`를 쓰고,
  잠금 직후·비활성화될 때마다 key window인지 확인해서 다시 가져와요. 이후 macOS에서 이 API가 막히면 이 부분을 다시 봐야 해요.

## 라이선스

[MIT](LICENSE)
