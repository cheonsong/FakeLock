import AppKit
import Carbon.HIToolbox

/// Carbon `RegisterEventHotKey` 래퍼. 손쉬운 사용 권한 없이 전역 단축키를 받아요.
final class HotKey {
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var eventHandler: EventHandlerRef?
    private static var nextID: UInt32 = 1
    private static let signature: OSType = 0x464B_4C4B // 'FKLK'

    private var ref: EventHotKeyRef?
    private let id: UInt32

    /// 마지막으로 실패한 RegisterEventHotKey의 OSStatus. 충돌(eventHotKeyExistsErr) 판별에 써요.
    private(set) static var lastError: OSStatus = noErr

    init?(keyCode: Int, modifiers: Int, handler: @escaping () -> Void) {
        HotKey.installHandlerIfNeeded()
        id = HotKey.nextID
        HotKey.nextID += 1
        let hotKeyID = EventHotKeyID(signature: HotKey.signature, id: id)
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr else {
            NSLog("FakeLock: RegisterEventHotKey 실패 (%d)", status)
            HotKey.lastError = status
            return nil
        }
        HotKey.handlers[id] = handler
    }

    convenience init?(combo: KeyCombo, handler: @escaping () -> Void) {
        self.init(keyCode: combo.keyCode, modifiers: combo.carbonModifiers, handler: handler)
    }

    #if DEBUG
    /// 키 입력을 흉내 내지 않고, 이 단축키가 눌렸을 때와 같은 Carbon 이벤트를 앱 안에서만 보내요.
    /// 등록된 ID → 핸들러 경로를 그대로 타요.
    func debugFire() {
        var event: EventRef?
        guard CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed),
                          0, EventAttributes(kEventAttributeNone), &event) == noErr, let event else { return }
        var hotKeyID = EventHotKeyID(signature: HotKey.signature, id: id)
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                          MemoryLayout<EventHotKeyID>.size, &hotKeyID)
        SendEventToEventTarget(event, GetApplicationEventTarget())
        ReleaseEvent(event)
    }
    #endif

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        HotKey.handlers[id] = nil
    }

    private static func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard status == noErr, hotKeyID.signature == HotKey.signature,
                  let handler = HotKey.handlers[hotKeyID.id] else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async(execute: handler)
            return noErr
        }, 1, &spec, nil, &eventHandler)
    }
}

enum Shortcut {
    #if DEBUG
    /// ⌃⌥⌘⇧U — DEBUG 빌드 전용 비상 해제
    static let emergencyKeyCode = kVK_ANSI_U
    static let emergencyModifiers = controlKey | optionKey | cmdKey | shiftKey
    #endif
}

/// 잠금 단축키 하나를 등록·교체해요. 설정 창에서 바꾸면 즉시 다시 등록하고, 실패하면 이전 단축키로 되돌려요.
final class LockShortcutCenter {
    enum ApplyError: LocalizedError {
        case missingModifier
        case systemShortcut(String)
        case registrationFailed(OSStatus)

        var errorDescription: String? {
            switch self {
            case .missingModifier:
                return String(localized: "The shortcut must include ⌃, ⌥ or ⌘.")
            case .systemShortcut(let combo):
                return String(localized: "\(combo) is used by a macOS system shortcut. Choose a different combination.")
            case .registrationFailed(let status):
                if status == OSStatus(eventHotKeyExistsErr) {
                    return String(localized: "This shortcut is already in use. Choose a different combination.")
                }
                return String(localized: "Couldn’t register the shortcut (error \(Int(status))).")
            }
        }
    }

    private let settings: AppSettings
    private let action: () -> Void
    private(set) var hotKey: HotKey?
    private var suspended = false

    init(settings: AppSettings, action: @escaping () -> Void) {
        self.settings = settings
        self.action = action
    }

    /// 앱 시작 시 저장된 단축키를 등록해요. 실패하면 false(메뉴에 표시만 하고 저장값은 그대로 둬요).
    @discardableResult
    func registerStored() -> Bool {
        hotKey = nil
        guard let combo = settings.lockShortcut else { return true }
        hotKey = HotKey(combo: combo, handler: action)
        return hotKey != nil
    }

    /// 새 단축키로 바꿔요. nil이면 단축키를 지워요.
    func apply(_ combo: KeyCombo?) -> Result<Void, ApplyError> {
        guard let combo else {
            hotKey = nil
            settings.storeLockShortcut(nil)
            return .success(())
        }
        guard combo.hasRequiredModifier else { return .failure(.missingModifier) }
        if LockShortcutCenter.isSystemShortcut(combo) { return .failure(.systemShortcut(combo.displayString)) }

        let previous = settings.lockShortcut
        hotKey = nil // 같은 조합을 다시 등록할 수 있게 먼저 풀어요.
        if let registered = HotKey(combo: combo, handler: action) {
            hotKey = registered
            settings.storeLockShortcut(combo)
            debugLog("lock shortcut → \(combo.displayString)")
            return .success(())
        }
        let status = HotKey.lastError
        debugLog("lock shortcut \(combo.displayString) rejected (\(status))")
        if let previous, !suspended { hotKey = HotKey(combo: previous, handler: action) }
        return .failure(.registrationFailed(status))
    }

    /// 단축키를 녹화하는 동안엔 잠시 풀어 둬요. 그래야 지금 단축키를 눌러도 잠기지 않고 녹화돼요.
    func suspend() {
        suspended = true
        hotKey = nil
    }

    func resume() {
        guard suspended else { return }
        suspended = false
        if hotKey == nil { registerStored() }
    }

    /// macOS 키보드 설정의 시스템 단축키(Spotlight, 스크린샷 등) 중 켜져 있는 것과 겹치는지 봐요.
    static func isSystemShortcut(_ combo: KeyCombo) -> Bool {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr,
              let list = unmanaged?.takeRetainedValue() as? [[String: Any]] else { return false }
        for entry in list {
            guard (entry[kHISymbolicHotKeyEnabled as String] as? Bool) == true,
                  let code = entry[kHISymbolicHotKeyCode as String] as? Int,
                  let mods = entry[kHISymbolicHotKeyModifiers as String] as? Int else { continue }
            let relevant = controlKey | optionKey | shiftKey | cmdKey
            if code == combo.keyCode, mods & relevant == combo.carbonModifiers & relevant { return true }
        }
        return false
    }
}
