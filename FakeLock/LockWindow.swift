import AppKit

/// 화면 하나를 덮는 borderless 창.
final class LockWindow: NSWindow {
    let isPrimary: Bool

    init(screen: NSScreen, isPrimary: Bool) {
        self.isPrimary = isPrimary
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = true
        backgroundColor = .black
        hasShadow = false
        isReleasedWhenClosed = false
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { isPrimary }
    override var canBecomeMain: Bool { isPrimary }

    // 잠금 중에는 ⌘W·⌘Q 같은 키 조합이 창이나 앱에 닿지 않게 삼켜요.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command) else { return super.performKeyEquivalent(with: event) }
        // 붙여넣기·전체 선택·실행 취소만 입력칸으로 보내요.
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "v": return NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: self)
        case "a": return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: self)
        default: return true
        }
    }
}
