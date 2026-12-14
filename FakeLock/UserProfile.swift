import AppKit
import Collaboration
import OpenDirectory

/// 현재 사용자의 이름·프로필 사진을 가져와요.
enum UserProfile {
    static var displayName: String {
        let full = NSFullUserName()
        return full.isEmpty ? NSUserName() : full
    }

    /// OpenDirectory → CSIdentity 순서로 찾고, 없으면 이니셜 원을 그려요.
    static func avatar(diameter: CGFloat) -> NSImage {
        let source = openDirectoryPhoto() ?? identityPhoto()
        if let source { return circular(source, diameter: diameter) }
        return initialsImage(diameter: diameter)
    }

    private static func openDirectoryPhoto() -> NSImage? {
        guard let node = try? ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeAuthentication)),
              let record = try? node.record(withRecordType: kODRecordTypeUsers, name: NSUserName(),
                                            attributes: [kODAttributeTypeJPEGPhoto, kODAttributeTypePicture])
        else { return nil }
        if let values = try? record.values(forAttribute: kODAttributeTypeJPEGPhoto),
           let data = values.first as? Data, let image = NSImage(data: data) {
            return image
        }
        if let values = try? record.values(forAttribute: kODAttributeTypePicture),
           let path = values.first as? String, let image = NSImage(contentsOfFile: path) {
            return image
        }
        return nil
    }

    private static func identityPhoto() -> NSImage? {
        guard let identity = CBIdentity(name: NSUserName(), authority: .default()) as? CBUserIdentity
            ?? CBIdentity(name: NSUserName(), authority: .local()) as? CBUserIdentity
        else { return nil }
        return identity.image
    }

    static func initials() -> String {
        let parts = displayName.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }.joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    private static func circular(_ image: NSImage, diameter: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: diameter, height: diameter), flipped: false) { rect in
            NSBezierPath(ovalIn: rect).addClip()
            let size = image.size
            let scale = max(rect.width / max(size.width, 1), rect.height / max(size.height, 1))
            let drawSize = NSSize(width: size.width * scale, height: size.height * scale)
            let origin = NSPoint(x: rect.midX - drawSize.width / 2, y: rect.midY - drawSize.height / 2)
            image.draw(in: NSRect(origin: origin, size: drawSize), from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
    }

    private static func initialsImage(diameter: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: diameter, height: diameter), flipped: false) { rect in
            let gradient = NSGradient(starting: NSColor(white: 0.66, alpha: 1), ending: NSColor(white: 0.45, alpha: 1))
            gradient?.draw(in: NSBezierPath(ovalIn: rect), angle: -90)
            let text = initials() as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: diameter * 0.4, weight: .medium).rounded(),
                .foregroundColor: NSColor.white,
            ]
            let textSize = text.size(withAttributes: attrs)
            text.draw(at: NSPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2), withAttributes: attrs)
            return true
        }
    }
}

extension NSFont {
    func rounded() -> NSFont {
        guard let descriptor = fontDescriptor.withDesign(.rounded) else { return self }
        return NSFont(descriptor: descriptor, size: pointSize) ?? self
    }
}
