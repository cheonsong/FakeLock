import AppKit
import Carbon.HIToolbox
import SwiftUI

/// 단축키 녹화 상태. 키 입력은 앱 안 로컬 이벤트 모니터로만 받아서 손쉬운 사용 권한이 필요 없어요.
final class ShortcutRecorderModel: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var message: String?
    @Published private(set) var isError = false

    private let settings: AppSettings
    private let center: LockShortcutCenter
    private var monitor: Any?

    init(settings: AppSettings, center: LockShortcutCenter) {
        self.settings = settings
        self.center = center
    }

    var title: String {
        if isRecording { return String(localized: "Type Shortcut…") }
        return settings.lockShortcut?.displayString ?? String(localized: "None")
    }

    func toggleRecording() {
        isRecording ? cancel() : start()
    }

    func start() {
        guard !isRecording else { return }
        isRecording = true
        setMessage(String(localized: "Press a new key combination. Press Esc to cancel."), error: false)
        center.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isRecording else { return event }
            self.handle(keyCode: Int(event.keyCode), flags: event.modifierFlags)
            return nil
        }
    }

    func cancel() {
        guard isRecording else { return }
        stopRecording()
        setMessage(nil, error: false)
    }

    func clear() {
        stopRecording()
        _ = center.apply(nil)
        setMessage(String(localized: "Shortcut cleared. You can still lock from the menu bar."), error: false)
    }

    func resetToDefault() {
        stopRecording()
        save(.defaultLock)
    }

    /// 녹화 중 눌린 키 하나를 처리해요. DEBUG 검증 경로도 이 함수를 그대로 불러요.
    func handle(keyCode: Int, flags: NSEvent.ModifierFlags) {
        let mods = flags.intersection([.control, .option, .shift, .command])
        if keyCode == kVK_Escape, mods.isEmpty {
            cancel()
            return
        }
        if keyCode == kVK_Delete || keyCode == kVK_ForwardDelete, mods.isEmpty {
            clear()
            return
        }
        let combo = KeyCombo(keyCode: keyCode, flags: mods)
        guard combo.hasRequiredModifier else {
            setMessage(String(localized: "Include at least one of ⌃, ⌥ or ⌘."), error: true)
            NSSound.beep()
            return // 계속 녹화해요.
        }
        stopRecording()
        save(combo)
    }

    private func save(_ combo: KeyCombo) {
        switch center.apply(combo) {
        case .success:
            setMessage(String(localized: "Shortcut changed to \(combo.displayString)."), error: false)
        case .failure(let error):
            setMessage(error.localizedDescription, error: true)
            NSSound.beep()
        }
        objectWillChange.send()
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
        center.resume()
    }

    private func setMessage(_ text: String?, error: Bool) {
        message = text
        isError = error
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}

struct ShortcutRecorderView: View {
    @ObservedObject var model: ShortcutRecorderModel
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 8) {
                Button(action: model.toggleRecording) {
                    Text(model.title)
                        .font(.system(size: 13, weight: .medium, design: model.isRecording ? .default : .rounded))
                        .foregroundStyle(model.isRecording ? Color.accentColor : Color.primary)
                        .frame(minWidth: 132)
                }
                .help(model.isRecording ? Text("Press Esc to cancel") : Text("Click, then type a new shortcut"))

                if settings.lockShortcut != nil || model.isRecording {
                    Button {
                        model.clear()
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear Shortcut")
                }
                if settings.lockShortcut != .defaultLock {
                    Button("Restore Default", action: model.resetToDefault)
                        .controlSize(.small)
                }
            }
        }
    }
}

/// 녹화 안내·오류 문구. 설정 창에서 단축키 행 아래 한 줄로 보여 줘요.
struct ShortcutRecorderMessage: View {
    @ObservedObject var model: ShortcutRecorderModel

    var body: some View {
        if let message = model.message {
            Text(message)
                .font(.callout)
                .foregroundStyle(model.isError ? Color.red : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
