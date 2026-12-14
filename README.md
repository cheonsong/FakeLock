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
- **메뉴바 앱**: Dock 아이콘 없이 메뉴바에만 있어요. 전역 단축키 **⌃⌥⌘L**로 바로 잠가요. 로그인 시 자동 실행도 켤 수 있어요.

요구 사항: macOS 13 Ventura 이상. Touch ID는 Touch ID가 있는 Mac이나 Magic Keyboard에서 동작해요.

## 설치

아직 서명·공증된 배포본은 없어서 소스에서 빌드해요.

```sh
brew install xcodegen
git clone https://github.com/cheonsong/FakeLock.git
cd FakeLock
scripts/build.sh Release
cp -R build/Build/Products/Release/FakeLock.app /Applications/
open /Applications/FakeLock.app
```

빌드한 앱은 ad-hoc 서명이라 다른 Mac으로 옮기면 Gatekeeper가 막을 수 있어요. 그땐 Finder에서 우클릭 → **열기**로 실행해요.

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

- 메뉴바 자물쇠 아이콘 → **지금 잠그기**, 또는 전역 단축키 **⌃⌥⌘L**
- 해제: Touch ID(잠금 화면이 뜨면 자동으로 시도) 또는 로그인 암호 입력 후 Return
- 메뉴 → **로그인 시 실행** (`SMAppService.mainApp`). 앱을 `/Applications`에 두고 켜는 게 좋아요.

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
| 로그 | `$TMPDIR/FakeLock-debug.log` (포커스 상태, 인증 결과) |

화면 오른쪽 아래에 남은 시간이 보여요. 이 코드는 전부 `#if DEBUG` 안에 있어서 Release 바이너리에는 들어가지 않아요.

## 동작 방식

| 항목 | 구현 |
|---|---|
| 화면 덮기 | `NSScreen`마다 borderless `NSWindow`, `level = CGShieldingWindowLevel()`, `canJoinAllSpaces · stationary · fullScreenAuxiliary`. `didChangeScreenParametersNotification`에서 창을 다시 깔아요 |
| 키오스크 | 잠금 중 `presentationOptions = hideDock, hideMenuBar, disableProcessSwitching, disableForceQuit, disableSessionTermination, disableHideApplication, disableAppleMenu`, 해제 시 원래 값으로 |
| 포커스 | `NSApp.activate(ignoringOtherApps:)`로 강제로 앞으로 가져오고, 잠금 창이 key window가 될 때까지 확인해요(아래 참고) |
| 잠자기 방지 | `IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep)`, 해제 시 release |
| 배경 | `NSWorkspace.desktopImageURL(for:)`를 Core Image로 가우시안 블러 |
| 시계·날짜 | 상단 가운데, 시스템 로캘 형식(12/24시간 자동) |
| 프로필 | OpenDirectory `JPEGPhoto`/`Picture` → Collaboration `CBUserIdentity.image`(CSIdentity 래퍼) → 없으면 이니셜 원 |
| 암호 검증 | `ODSession.default()` → `kODNodeTypeAuthentication` 노드 → `kODRecordTypeUsers`/`NSUserName()` 레코드의 `verifyPassword`. 틀리면 입력칸이 흔들려요 |
| 전역 단축키 | Carbon `RegisterEventHotKey` (손쉬운 사용 권한 불필요) |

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
