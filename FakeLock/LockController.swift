import AppKit
import IOKit.pwr_mgt

/// 잠금 상태 전체(창·키오스크·잠자기 방지·인증)를 관리해요.
final class LockController: LockViewDelegate {
    var onStateChange: ((Bool) -> Void)?
    private(set) var isLocked = false

    private var windows: [LockWindow] = []
    private var lockViews: [LockView] = []
    private var savedPresentationOptions: NSApplication.PresentationOptions = []
    private var sleepAssertion: IOPMAssertionID = IOPMAssertionID(0)
    private var screenObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?
    private var biometric: BiometricSession?
    private var biometricDone = false
    private var verifying = false

    #if DEBUG
    private var debugDeadline: Date?
    private var debugTimer: Timer?
    private var keyMonitor: Any?
    #endif

    private static let kioskOptions: NSApplication.PresentationOptions = [
        .hideDock, .hideMenuBar, .disableProcessSwitching, .disableForceQuit,
        .disableSessionTermination, .disableHideApplication, .disableAppleMenu,
    ]

    // MARK: - 잠금

    func lock() {
        guard !isLocked else { return }
        isLocked = true
        biometricDone = false
        verifying = false

        activateApp()
        savedPresentationOptions = NSApp.presentationOptions
        NSApp.presentationOptions = Self.kioskOptions
        preventDisplaySleep()
        buildWindows()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.rebuildWindows() }
        // 다른 앱이 앞으로 나오려 하면 다시 활성화해서 키오스크 옵션과 포커스를 유지해요.
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.isLocked else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.ensureFocus() }
        }

        startDebugSafety()
        debugLog("locked")
        onStateChange?(true)
    }

    func unlock() {
        guard isLocked else { return }
        isLocked = false
        biometric?.cancel()
        biometric = nil
        stopDebugSafety()
        [screenObserver, activeObserver].compactMap { $0 }.forEach(NotificationCenter.default.removeObserver)
        screenObserver = nil
        activeObserver = nil

        let closing = windows
        windows = []
        lockViews.forEach { $0.stop() }
        lockViews = []
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            closing.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: {
            closing.forEach { $0.orderOut(nil); $0.close() }
        })

        NSApp.presentationOptions = savedPresentationOptions
        allowDisplaySleep()
        debugLog("unlocked")
        onStateChange?(false)
    }

    // MARK: - 창

    private func buildWindows() {
        let screens = NSScreen.screens
        let background = AppSettings.shared.backgroundConfig
        // 메뉴바가 있는 화면(screens[0])에 로그인 영역을 그려요.
        for (index, screen) in screens.enumerated() {
            let isPrimary = index == 0
            let window = LockWindow(screen: screen, isPrimary: isPrimary)
            let view = LockView(frame: NSRect(origin: .zero, size: screen.frame.size), isPrimary: isPrimary)
            view.delegate = self
            window.contentView = view
            window.orderFrontRegardless()
            windows.append(window)
            lockViews.append(view)
            Wallpaper.render(for: screen, config: background) { [weak view] image in
                view?.setBackground(image, dimmed: background.mode != .color)
            }
        }
        windows.first?.makeKeyAndOrderFront(nil)
        focusPrimary()
        DispatchQueue.main.async { [weak self] in self?.ensureFocus() }
        startBiometricIfPossible()
    }

    private func rebuildWindows() {
        guard isLocked else { return }
        biometric?.cancel()
        biometric = nil
        lockViews.forEach { $0.stop() }
        windows.forEach { $0.orderOut(nil); $0.close() }
        windows = []
        lockViews = []
        buildWindows()
    }

    private var primaryView: LockView? { lockViews.first }

    private func focusPrimary() {
        windows.first?.makeKey()
        primaryView?.focusPassword()
    }

    /// macOS 14+의 `NSApp.activate()`는 협조적 활성화라서 다른 앱이 앞에 있으면 포커스를 못 가져와요.
    /// 그러면 키 입력이 뒤에 있는 앱으로 새기 때문에, 강제로 앞으로 가져오는 옛 API를 써요.
    private func activateApp() {
        NSApp.activate(ignoringOtherApps: true)
        NSRunningApplication.current.activate(options: [.activateAllWindows])
    }

    /// 잠금 창이 실제로 키 입력을 받는지 확인하고, 아니면 몇 번 더 가져와요.
    private func ensureFocus(attempt: Int = 0) {
        guard isLocked else { return }
        let primaryKey = windows.first?.isKeyWindow ?? false
        debugLog("focus check #\(attempt): active=\(NSApp.isActive) primaryKey=\(primaryKey) " +
                 "frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "-")")
        guard !(NSApp.isActive && primaryKey), attempt < 10 else { return }
        activateApp()
        focusPrimary()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.ensureFocus(attempt: attempt + 1) }
    }

    // MARK: - 인증

    private func startBiometricIfPossible() {
        guard !biometricDone, let primary = primaryView else { return }
        let session = BiometricSession()
        guard session.isAvailable else {
            primary.hideBiometricView(hint: String(localized: "Enter Password"))
            return
        }
        biometric = session
        primary.showBiometricView(session.makeView())
        // 창이 화면에 올라온 다음 인증을 시작해야 인라인 뷰가 붙어 있어요.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self, weak session] in
            guard let self, let session, self.isLocked, self.biometric === session else { return }
            session.start { [weak self] outcome in
                guard let self, self.isLocked, self.biometric === session else { return }
                self.biometricDone = true
                switch outcome {
                case .success:
                    debugLog("Touch ID success")
                    self.unlock()
                case .fallback(let hint):
                    debugLog("Touch ID fallback: \(hint)")
                    self.biometric = nil
                    self.primaryView?.hideBiometricView(hint: hint)
                    self.focusPrimary()
                }
            }
        }
    }

    func lockView(_ view: LockView, didSubmitPassword password: String) {
        guard isLocked, !verifying else { return }
        verifying = true
        view.setVerifying(true)
        PasswordVerifier.verify(password) { [weak self, weak view] ok in
            guard let self else { return }
            debugLog("password verify: \(ok ? "ok" : "rejected")")
            self.verifying = false
            guard self.isLocked else { return }
            if ok {
                self.unlock()
            } else {
                view?.setVerifying(false)
                view?.rejectPassword()
            }
        }
    }

    // MARK: - 디스플레이 잠자기 방지

    private func preventDisplaySleep() {
        guard sleepAssertion == 0 else { return }
        let result = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 "FakeLock lock screen" as CFString,
                                                 &sleepAssertion)
        if result != kIOReturnSuccess {
            NSLog("FakeLock: IOPMAssertion 생성 실패 (%d)", result)
            sleepAssertion = 0
        }
    }

    private func allowDisplaySleep() {
        guard sleepAssertion != 0 else { return }
        IOPMAssertionRelease(sleepAssertion)
        sleepAssertion = 0
    }

    // MARK: - DEBUG 안전장치

    private func startDebugSafety() {
        #if DEBUG
        // 입력칸에 포커스가 있으면 secure input 때문에 전역 단축키가 막힐 수 있어서, 앱 안 키 모니터로도 받아요.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let mods = event.modifierFlags.intersection([.control, .option, .command, .shift])
            if mods == [.control, .option, .command, .shift], event.keyCode == UInt16(Shortcut.emergencyKeyCode) {
                debugLog("emergency unlock (key monitor)")
                self?.unlock()
                return nil
            }
            return event
        }
        let seconds = DebugSettings.maxLockSeconds
        guard seconds > 0 else {
            lockViews.forEach { $0.setDebugText("DEBUG · 비상 해제 ⌃⌥⌘⇧U") }
            return
        }
        debugDeadline = Date().addingTimeInterval(TimeInterval(seconds))
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.debugTick() }
        RunLoop.main.add(timer, forMode: .common)
        debugTimer = timer
        debugTick()
        // 자가 테스트: 실제 키 입력을 흉내 내지 않고 암호 검증 경로를 앱 안에서 직접 태워요.
        if let selfTest = UserDefaults.standard.string(forKey: DebugSettings.selfTestPasswordKey), let view = primaryView {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self, weak view] in
                guard let self, let view else { return }
                debugLog("self-test: submitting password (\(selfTest.count) chars)")
                self.lockView(view, didSubmitPassword: selfTest)
            }
        }
        #endif
    }

    private func stopDebugSafety() {
        #if DEBUG
        debugTimer?.invalidate()
        debugTimer = nil
        debugDeadline = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        #endif
    }

    #if DEBUG
    private func debugTick() {
        guard let deadline = debugDeadline else { return }
        let remaining = Int(ceil(deadline.timeIntervalSinceNow))
        if remaining <= 0 {
            debugLog("max lock time reached")
            unlock()
            return
        }
        lockViews.forEach { $0.setDebugText("DEBUG · \(remaining)초 뒤 자동 해제 · 비상 해제 ⌃⌥⌘⇧U") }
    }
    #endif
}

#if DEBUG
enum DebugSettings {
    static let maxLockKey = "debugMaxLockSeconds"
    static let lockOnLaunchKey = "debugLockOnLaunch"
    static let selfTestPasswordKey = "debugSelfTestPassword"
    static let openSettingsKey = "debugOpenSettings"
    static let recordShortcutKey = "debugRecordShortcut"
    static let fireLockHotKeyKey = "debugFireLockHotKey"
    static let choices = [0, 15, 30, 60, 300]

    /// 기본 30초. `-debugMaxLockSeconds 0`처럼 실행 인자로도 덮어쓸 수 있어요.
    static var maxLockSeconds: Int {
        get {
            // 실행 인자(-debugMaxLockSeconds 20)는 문자열로 들어와서 integer(forKey:)로 읽어요.
            UserDefaults.standard.object(forKey: maxLockKey) == nil ? 30 : UserDefaults.standard.integer(forKey: maxLockKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: maxLockKey) }
    }

    static var lockOnLaunch: Bool { UserDefaults.standard.bool(forKey: lockOnLaunchKey) }
}
#endif

/// DEBUG 빌드에서만 $TMPDIR/FakeLock-debug.log 에 남겨요. Release에서는 아무것도 하지 않아요.
func debugLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    let line = "\(ISO8601DateFormatter().string(from: Date())) \(message())\n"
    let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("FakeLock-debug.log")
    if let handle = try? FileHandle(forWritingTo: url) {
        handle.seekToEndOfFile()
        handle.write(Data(line.utf8))
        try? handle.close()
    } else {
        try? Data(line.utf8).write(to: url)
    }
    #endif
}
