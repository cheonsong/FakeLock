import Carbon.HIToolbox

/// Carbon `RegisterEventHotKey` 래퍼. 손쉬운 사용 권한 없이 전역 단축키를 받아요.
final class HotKey {
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var eventHandler: EventHandlerRef?
    private static var nextID: UInt32 = 1
    private static let signature: OSType = 0x464B_4C4B // 'FKLK'

    private var ref: EventHotKeyRef?
    private let id: UInt32

    init?(keyCode: Int, modifiers: Int, handler: @escaping () -> Void) {
        HotKey.installHandlerIfNeeded()
        id = HotKey.nextID
        HotKey.nextID += 1
        let hotKeyID = EventHotKeyID(signature: HotKey.signature, id: id)
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr else {
            NSLog("FakeLock: RegisterEventHotKey 실패 (%d)", status)
            return nil
        }
        HotKey.handlers[id] = handler
    }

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
    /// ⌃⌥⌘L
    static let lockKeyCode = kVK_ANSI_L
    static let lockModifiers = controlKey | optionKey | cmdKey

    #if DEBUG
    /// ⌃⌥⌘⇧U — DEBUG 빌드 전용 비상 해제
    static let emergencyKeyCode = kVK_ANSI_U
    static let emergencyModifiers = controlKey | optionKey | cmdKey | shiftKey
    #endif
}
