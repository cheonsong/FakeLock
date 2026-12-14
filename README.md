# FakeLock

**English** · [한국어](README.ko.md)

A macOS menu bar app that makes your Mac **look** locked without actually locking it.
FakeLock covers every display with a lock screen, and you unlock it with your Mac login password or Touch ID.

![Lock screen](docs/lock-screen.png)

> [!WARNING]
> FakeLock is **not a security tool.** Your session stays signed in. Anyone who force-restarts the Mac or connects over SSH or Screen Sharing can still get in.
> When you leave your Mac unattended, use the real lock (⌃⌘Q).

## Why

A real lock or sleep can pause your work. FakeLock only hides the screen, so your Mac stays awake.
Use it when a long build, download, or agent task should keep running while your screen looks locked.

## Features

- **Covers every display**, including monitors you plug in or unplug while locked, and every Space.
- **Looks like the real lock screen**: blurred wallpaper, clock and date, your profile picture and name.
- **Unlock with your Mac login password.** A wrong password shakes the field.
- **Unlock with Touch ID.** The fingerprint prompt appears on the lock screen as soon as it shows.
- **Blocks escape routes while locked**: hides the Dock and menu bar, and disables ⌘Tab, Force Quit (⌥⌘⎋) and log out.
- **Keeps the display awake** while locked.
- **Lives in the menu bar** with no Dock icon. Lock instantly with a global shortcut (default **⌃⌥⌘L**).
- **Customizable**: record your own shortcut, and choose the background (current wallpaper, an image file or a solid color) and how much to blur it.
- **Updates itself** when a new version is released.

**Requirements:** macOS 13 Ventura or later. Touch ID needs a Mac or Magic Keyboard with Touch ID.

> [!NOTE]
> The app's interface is currently in Korean. Menu names below show the Korean label with its English meaning.

## Install

### Download (recommended)

1. Download `FakeLock-<version>.zip` from the [latest release](https://github.com/cheonsong/FakeLock/releases/latest) and unzip it.
2. Move `FakeLock.app` to `/Applications`.
3. Open it once. FakeLock isn't notarized by Apple, so macOS blocks it the first time ("FakeLock Not Opened"). Allow it in one of these ways:
   - Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**, or
   - Run this in Terminal:
     ```sh
     xattr -dr com.apple.quarantine /Applications/FakeLock.app
     ```

> [!IMPORTANT]
> Move the app to `/Applications` **before** you open it. If you open it from Downloads, macOS runs it from a temporary location and automatic updates can't be installed.

You only need to do this once. After that, FakeLock updates itself.

### Build from source

Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
git clone https://github.com/cheonsong/FakeLock.git
cd FakeLock
scripts/build.sh Release
cp -R build/Build/Products/Release/FakeLock.app /Applications/
open /Applications/FakeLock.app
```

An app you build yourself opens without the Gatekeeper warning. On first launch it may offer to update to the latest release. That's fine.

## Usage

| To | Do this |
|---|---|
| Lock | Press **⌃⌥⌘L**, or click the lock icon in the menu bar → **지금 잠그기** (Lock Now) |
| Unlock | Touch the Touch ID sensor, or type your Mac login password and press Return |
| Change settings | Menu bar icon → **설정…** (Settings, ⌘,) |
| Check for updates | Menu bar icon → **업데이트 확인…** (Check for Updates) |
| Start at login | Menu bar icon → **로그인 시 실행** (Launch at Login) |

If Touch ID isn't available (for example, with the lid closed on an external display), only the password field is shown.

## Settings

![Settings](docs/settings.png)

- **Lock shortcut**: click the shortcut and press a new combination. It must include ⌃, ⌥ or ⌘. Press Esc to cancel, or ⓧ to remove the shortcut and lock from the menu only.
- **Background**: current wallpaper (default), an image file, or a solid color. If the image file is moved or deleted, FakeLock falls back to your wallpaper.
- **Blur**: from 0 (no blur) to 60. The preview shows what the lock screen will look like.
- **Automatically check for updates**: on by default, once a day.

| Image background | Solid color |
|---|---|
| ![Image background](docs/lock-image.png) | ![Solid color background](docs/lock-color.png) |

## Limitations

- It's not a real lock. Other user sessions, SSH and Screen Sharing are unaffected.
- The power button, hot corners, Mission Control gestures and the real lock shortcut (⌃⌘Q) still work. The lock screen stays on top in every Space.
- FakeLock rejects shortcuts that clash with macOS system shortcuts. It can't detect a shortcut another app already uses. If your shortcut doesn't lock, pick a different one.

## Development

Build, test and release notes are in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) (Korean).

## License

[MIT](LICENSE)
