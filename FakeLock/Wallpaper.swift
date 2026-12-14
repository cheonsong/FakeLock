import AppKit
import CoreImage

/// 화면별 배경화면을 흐리게 만든 이미지. 같은 파일·크기는 캐시해요.
enum Wallpaper {
    private static var cache: [String: CGImage] = [:]
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static func blurred(for screen: NSScreen, completion: @escaping (CGImage?) -> Void) {
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return completion(nil) }
        let pixelSize = CGSize(width: screen.frame.width * screen.backingScaleFactor,
                               height: screen.frame.height * screen.backingScaleFactor)
        let key = "\(url.path)|\(Int(pixelSize.width))x\(Int(pixelSize.height))"
        if let cached = cache[key] { return completion(cached) }

        DispatchQueue.global(qos: .userInitiated).async {
            let image = render(url: url, pixelSize: pixelSize)
            DispatchQueue.main.async {
                if let image { cache[key] = image }
                completion(image)
            }
        }
    }

    private static func render(url: URL, pixelSize: CGSize) -> CGImage? {
        guard let source = loadImage(url) else { return nil }
        // 화면을 꽉 채우도록(aspect fill) 줄인 다음 흐리게 해요. 작은 이미지에서 블러하면 빠르고 결과도 같아요.
        let working = CGSize(width: pixelSize.width / 2, height: pixelSize.height / 2)
        let scale = max(working.width / source.extent.width, working.height / source.extent.height)
        var image = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let cropOrigin = CGPoint(x: (image.extent.width - working.width) / 2 + image.extent.minX,
                                 y: (image.extent.height - working.height) / 2 + image.extent.minY)
        let cropRect = CGRect(origin: cropOrigin, size: working)

        image = image.clampedToExtent()
            .applyingGaussianBlur(sigma: 28)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.15,
                                                             kCIInputBrightnessKey: -0.04])
            .cropped(to: cropRect)
        return ciContext.createCGImage(image, from: cropRect)
    }

    private static func loadImage(_ url: URL) -> CIImage? {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue,
           let image = CIImage(contentsOf: url) {
            return image
        }
        // 동적 배경화면 등 파일로 읽을 수 없으면 NSImage로 한 번 더 시도해요.
        if let nsImage = NSImage(contentsOf: url),
           let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return CIImage(cgImage: cg)
        }
        return nil
    }
}
