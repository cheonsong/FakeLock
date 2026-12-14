import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let lockController = LockController()
    private var statusItem: NSStatusItem!
    private let settings = AppSettings.shared
    private lazy var shortcutCenter = LockShortcutCenter(settings: settings) { [weak self] in
        self?.lockController.lock()
    }
    private let updater = Updater()
    private var settingsWindow: SettingsWindowController?
    private var lockMenuItem: NSMenuItem!
    private var loginItemMenuItem: NSMenuItem!
    private var cancellables: Set<AnyCancellable> = []
    #if DEBUG
    private var emergencyHotKey: HotKey?
    private var maxLockMenu = NSMenu()
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        if !shortcutCenter.registerStored() {
            debugLog("stored lock shortcut could not be registered")
        }
        settings.$lockShortcut
            .receive(on: DispatchQueue.main)
            .sink { [weak self] combo in self?.updateLockMenuItem(combo) }
            .store(in: &cancellables)
        #if DEBUG
        emergencyHotKey = HotKey(keyCode: Shortcut.emergencyKeyCode, modifiers: Shortcut.emergencyModifiers) { [weak self] in
            debugLog("emergency unlock (hotkey)")
            self?.lockController.unlock()
        }
        runDebugLaunchActions()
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

        lockMenuItem = NSMenuItem(title: String(localized: "Lock Now"), action: #selector(lockNow), keyEquivalent: "")
        lockMenuItem.target = self
        menu.addItem(lockMenuItem)
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        let updateItem = NSMenuItem(title: String(localized: "Check for Updates…"), action: #selector(checkForUpdates), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)
        loginItemMenuItem = NSMenuItem(title: String(localized: "Launch at Login"), action: #selector(toggleLoginItem), keyEquivalent: "")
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
        let quit = NSMenuItem(title: String(localized: "Quit FakeLock"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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

    /// 메뉴의 단축키 표시를 설정 값에 맞춰요. 단축키를 지웠으면 표시도 없애요.
    private func updateLockMenuItem(_ combo: KeyCombo?) {
        lockMenuItem.keyEquivalent = combo?.menuKeyEquivalent ?? ""
        lockMenuItem.keyEquivalentModifierMask = combo?.modifierFlags ?? []
        debugLog("menu shortcut → \(combo?.displayString ?? "none")")
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(settings: settings, shortcutCenter: shortcutCenter, updater: updater)
        }
        settingsWindow?.show()
    }

    @objc private func checkForUpdates() {
        updater.checkForUpdates()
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
            alert.messageText = String(localized: "Couldn’t change the Launch at Login setting.")
            alert.runModal()
        }
    }

    #if DEBUG
    @objc private func setMaxLock(_ sender: NSMenuItem) {
        DebugSettings.maxLockSeconds = sender.tag
    }

    /// 실행 인자로 검증 경로를 태워요. 키 입력을 흉내 내지 않아요(README의 DEBUG 표 참고).
    private func runDebugLaunchActions() {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: DebugSettings.openSettingsKey) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.openSettings() }
        }
        if let spec = defaults.string(forKey: DebugSettings.recordShortcutKey) {
            guard let combo = KeyCombo(spec: spec) else {
                debugLog("debugRecordShortcut: cannot parse \(spec)")
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self else { return }
                self.openSettings()
                debugLog("debugRecordShortcut: recording \(combo.displayString)")
                self.settingsWindow?.debugRecord(combo)
            }
        }
        if defaults.bool(forKey: DebugSettings.fireLockHotKeyKey) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self else { return }
                let current = self.settings.lockShortcut?.displayString ?? "none"
                guard let hotKey = self.shortcutCenter.hotKey else {
                    debugLog("debugFireLockHotKey: no registered hot key (\(current))")
                    return
                }
                debugLog("debugFireLockHotKey: firing \(current)")
                hotKey.debugFire()
            }
        }
        if DebugSettings.lockOnLaunch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.lockController.lock() }
        }
    }
    #endif

    private static func statusImage(locked: Bool) -> NSImage? {
        let image = NSImage(systemSymbolName: locked ? "lock.fill" : "lock", accessibilityDescription: "FakeLock")
        image?.isTemplate = true
        return image
    }
}
