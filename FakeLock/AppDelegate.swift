import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let lockController = LockController()
    private var statusItem: NSStatusItem!
    private var lockHotKey: HotKey?
    private var loginItemMenuItem: NSMenuItem!
    #if DEBUG
    private var emergencyHotKey: HotKey?
    private var maxLockMenu = NSMenu()
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()

        lockHotKey = HotKey(keyCode: Shortcut.lockKeyCode, modifiers: Shortcut.lockModifiers) { [weak self] in
            self?.lockController.lock()
        }
        #if DEBUG
        emergencyHotKey = HotKey(keyCode: Shortcut.emergencyKeyCode, modifiers: Shortcut.emergencyModifiers) { [weak self] in
            debugLog("emergency unlock (hotkey)")
            self?.lockController.unlock()
        }
        if DebugSettings.lockOnLaunch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.lockController.lock() }
        }
        #endif

        lockController.onStateChange = { [weak self] locked in
            self?.statusItem.button?.image = Self.statusImage(locked: locked)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        lockController.unlock()
    }

    // MARK: - 메뉴

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = Self.statusImage(locked: false)

        let menu = NSMenu()
        menu.delegate = self

        let lockItem = NSMenuItem(title: "지금 잠그기", action: #selector(lockNow), keyEquivalent: "l")
        lockItem.keyEquivalentModifierMask = [.control, .option, .command]
        lockItem.target = self
        menu.addItem(lockItem)
        menu.addItem(.separator())

        loginItemMenuItem = NSMenuItem(title: "로그인 시 실행", action: #selector(toggleLoginItem), keyEquivalent: "")
        loginItemMenuItem.target = self
        menu.addItem(loginItemMenuItem)

        #if DEBUG
        menu.addItem(.separator())
        let debugHeader = NSMenuItem(title: "DEBUG", action: nil, keyEquivalent: "")
        debugHeader.isEnabled = false
        menu.addItem(debugHeader)
        let maxLockItem = NSMenuItem(title: "최대 잠금 시간", action: nil, keyEquivalent: "")
        for seconds in DebugSettings.choices {
            let title = seconds == 0 ? "끔" : (seconds < 60 ? "\(seconds)초" : "\(seconds / 60)분")
            let item = NSMenuItem(title: title, action: #selector(setMaxLock(_:)), keyEquivalent: "")
            item.tag = seconds
            item.target = self
            maxLockMenu.addItem(item)
        }
        maxLockItem.submenu = maxLockMenu
        menu.addItem(maxLockItem)
        let emergency = NSMenuItem(title: "비상 해제: ⌃⌥⌘⇧U", action: nil, keyEquivalent: "")
        emergency.isEnabled = false
        menu.addItem(emergency)
        #endif

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "FakeLock 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        loginItemMenuItem.state = LoginItem.isEnabled ? .on : .off
        #if DEBUG
        let current = DebugSettings.maxLockSeconds
        maxLockMenu.items.forEach { $0.state = $0.tag == current ? .on : .off }
        #endif
    }

    @objc private func lockNow() {
        // 메뉴가 닫힌 다음에 잠가야 메뉴 트래킹과 겹치지 않아요.
        DispatchQueue.main.async { [weak self] in self?.lockController.lock() }
    }

    @objc private func toggleLoginItem() {
        do {
            try LoginItem.setEnabled(!LoginItem.isEnabled)
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "로그인 시 실행 설정을 바꾸지 못했어요"
            alert.runModal()
        }
    }

    #if DEBUG
    @objc private func setMaxLock(_ sender: NSMenuItem) {
        DebugSettings.maxLockSeconds = sender.tag
    }
    #endif

    private static func statusImage(locked: Bool) -> NSImage? {
        let image = NSImage(systemSymbolName: locked ? "lock.fill" : "lock", accessibilityDescription: "FakeLock")
        image?.isTemplate = true
        return image
    }
}
