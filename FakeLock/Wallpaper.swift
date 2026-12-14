import AppKit
import CoreImage

/// 잠금화면 배경. 설정(현재 바탕화면·이미지 파일·단색 + 흐림 강도)에 따라 화면 크기에 맞게 그려요.
/// 같은 설정·크기는 캐시해요.
enum Wallpaper {
    private static var cache: [String: CGImage] = [:]
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// 잠금화면용. 화면 픽셀 크기의 절반에서 흐리게 처리해요(결과는 같고 훨씬 빨라요).
    static func render(for screen: NSScreen, config: BackgroundConfig, completion: @escaping (CGImage?) -> Void) {
        let working = CGSize(width: screen.frame.width * screen.backingScaleFactor / 2,
                             height: screen.frame.height * screen.backingScaleFactor / 2)
        render(config: config, screen: screen, size: working, completion: completion)
    }

    /// 설정 창 미리보기용. 주 화면 비율로 작게 그리고, 블러도 같은 비율로 줄여서 실제와 같은 느낌이 나게 해요.
    static func preview(config: BackgroundConfig, width: CGFloat, completion: @escaping (CGImage?) -> Void) {
        guard let screen = NSScreen.screens.first else { return completion(nil) }
        let size = CGSize(width: width, height: (width * screen.frame.height / screen.frame.width).rounded())
        render(config: config, screen: screen, size: size, completion: completion)
    }

    private static func render(config: BackgroundConfig, screen: NSScreen, size: CGSize,
                               completion: @escaping (CGImage?) -> Void) {
        // blurRadius는 화면 포인트 기준이에요. 렌더링 크기에 맞춰 시그마를 바꿔요.
        let sigma = config.blurRadius * Double(size.width / screen.frame.width)
        let source = sourceURL(for: config, screen: screen)
        let key = "\(config.cacheKey)|\(source?.path ?? "-")|\(Int(size.width))x\(Int(size.height))"
        if let cached = cache[key] { return completion(cached) }

        DispatchQueue.global(qos: .userInitiated).async {
            let image: CGImage?
            if config.mode == .color {
                image = solid(config.color, size: size)
            } else if let source {
                image = render(url: source, size: size, sigma: sigma)
            } else {
                image = nil
            }
            DispatchQueue.main.async {
                if let image {
                    if cache.count > 24 { cache.removeAll() } // 미리보기 슬라이더로 쌓이는 것만 막아요.
                    cache[key] = image
                }
                completion(image)
            }
        }
    }

    private static func sourceURL(for config: BackgroundConfig, screen: NSScreen) -> URL? {
        switch config.mode {
        case .desktop: return NSWorkspace.shared.desktopImageURL(for: screen)
        case .image: return config.imagePath.map { URL(fileURLWithPath: $0) }
        case .color: return nil
        }
    }

    private static func solid(_ color: NSColor, size: CGSize) -> CGImage? {
        let rgb = color.usingColorSpace(.sRGB) ?? color
        let ci = CIImage(color: CIColor(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent))
            .cropped(to: CGRect(origin: .zero, size: size))
        return ciContext.createCGImage(ci, from: ci.extent)
    }

    private static func render(url: URL, size: CGSize, sigma: Double) -> CGImage? {
        guard let source = loadImage(url) else { return nil }
        // 화면을 꽉 채우도록(aspect fill) 줄인 다음 흐리게 해요.
        let scale = max(size.width / source.extent.width, size.height / source.extent.height)
        var image = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let cropOrigin = CGPoint(x: (image.extent.width - size.width) / 2 + image.extent.minX,
                                 y: (image.extent.height - size.height) / 2 + image.extent.minY)
        let cropRect = CGRect(origin: cropOrigin, size: size)

        if sigma > 0.01 {
            image = image.clampedToExtent()
                .applyingGaussianBlur(sigma: sigma)
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.15,
                                                                 kCIInputBrightnessKey: -0.04])
        }
        return ciContext.createCGImage(image.cropped(to: cropRect), from: cropRect)
    }

    private static func loadImage(_ url: URL) -> CIImage? {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue,
           let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) {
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
