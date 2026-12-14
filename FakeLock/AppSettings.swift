import AppKit
import Combine

enum BackgroundMode: String, CaseIterable, Identifiable {
    case desktop, image, color
    var id: String { rawValue }

    var title: String {
        switch self {
        case .desktop: return String(localized: "Current Wallpaper")
        case .image: return String(localized: "Image File")
        case .color: return String(localized: "Solid Color")
        }
    }
}

/// 잠금화면 배경 설정 한 벌. Wallpaper가 이 값으로 그려요.
struct BackgroundConfig: Equatable {
    var mode: BackgroundMode
    var imagePath: String?
    var color: NSColor
    /// 화면 포인트 기준 가우시안 블러 반경. 0이면 흐림 없음.
    var blurRadius: Double

    var cacheKey: String {
        let rgb = color.usingColorSpace(.sRGB) ?? color
        return "\(mode.rawValue)|\(imagePath ?? "")|\(rgb.redComponent),\(rgb.greenComponent),\(rgb.blueComponent)|\(blurRadius)"
    }
}

/// UserDefaults에 저장되는 사용자 설정. 설정 창(SwiftUI)과 앱 나머지가 같은 인스턴스를 봐요.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    enum Key {
        static let lockKeyCode = "lockShortcutKeyCode"
        static let lockModifiers = "lockShortcutModifiers"
        static let backgroundMode = "backgroundMode"
        static let backgroundImagePath = "backgroundImagePath"
        static let backgroundColor = "backgroundColor"
        static let blurRadius = "backgroundBlurRadius"
    }

    static let defaultBlurRadius = 28.0
    static let maxBlurRadius = 60.0
    static let defaultColor = NSColor(srgbRed: 0.16, green: 0.20, blue: 0.30, alpha: 1)

    private let defaults: UserDefaults

    /// 비어 있으면 단축키 없음(지운 상태).
    @Published private(set) var lockShortcut: KeyCombo?
    @Published var backgroundMode: BackgroundMode { didSet { defaults.set(backgroundMode.rawValue, forKey: Key.backgroundMode) } }
    @Published var backgroundImagePath: String? { didSet { defaults.set(backgroundImagePath, forKey: Key.backgroundImagePath) } }
    @Published var backgroundColor: NSColor { didSet { defaults.set(Self.hex(backgroundColor), forKey: Key.backgroundColor) } }
    @Published var blurRadius: Double { didSet { defaults.set(blurRadius, forKey: Key.blurRadius) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: Key.lockKeyCode) == nil {
            lockShortcut = .defaultLock
        } else {
            let code = defaults.integer(forKey: Key.lockKeyCode)
            lockShortcut = code < 0 ? nil : KeyCombo(keyCode: code, carbonModifiers: defaults.integer(forKey: Key.lockModifiers))
        }
        backgroundMode = BackgroundMode(rawValue: defaults.string(forKey: Key.backgroundMode) ?? "") ?? .desktop
        backgroundImagePath = defaults.string(forKey: Key.backgroundImagePath)
        backgroundColor = defaults.string(forKey: Key.backgroundColor).flatMap(Self.color(hex:)) ?? Self.defaultColor
        blurRadius = defaults.object(forKey: Key.blurRadius) == nil
            ? Self.defaultBlurRadius
            : min(max(defaults.double(forKey: Key.blurRadius), 0), Self.maxBlurRadius)
    }

    /// 단축키는 등록에 성공했을 때만 저장해요. LockShortcutCenter가 불러요.
    func storeLockShortcut(_ combo: KeyCombo?) {
        lockShortcut = combo
        defaults.set(combo?.keyCode ?? -1, forKey: Key.lockKeyCode)
        defaults.set(combo?.carbonModifiers ?? 0, forKey: Key.lockModifiers)
    }

    /// 잠금 시점의 배경 설정. 고른 이미지 파일이 없어졌으면 기본값(현재 바탕화면)으로 되돌려요.
    var backgroundConfig: BackgroundConfig {
        if backgroundMode == .image, !imageFileExists {
            debugLog("background image missing → desktop")
            backgroundMode = .desktop
            backgroundImagePath = nil
        }
        return BackgroundConfig(mode: backgroundMode, imagePath: backgroundImagePath,
                                color: backgroundColor, blurRadius: blurRadius)
    }

    var imageFileExists: Bool {
        guard let path = backgroundImagePath else { return false }
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && !isDir.boolValue
    }

    // MARK: - 색 저장

    private static func hex(_ color: NSColor) -> String {
        let c = color.usingColorSpace(.sRGB) ?? defaultColor
        return String(format: "#%02X%02X%02X", Int(round(c.redComponent * 255)),
                      Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }

    static func color(hex: String) -> NSColor? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
        return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                       blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
