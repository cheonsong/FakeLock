import AppKit

protocol LockViewDelegate: AnyObject {
    func lockView(_ view: LockView, didSubmitPassword password: String)
}

/// 잠금 화면 한 장. 흐린 배경화면 + 시계, 주 화면에는 프로필·암호 입력칸까지 그려요.
final class LockView: NSView, NSTextFieldDelegate {
    weak var delegate: LockViewDelegate?

    private let backgroundLayer = CALayer()
    private let dimLayer = CALayer()
    private let dateLabel = LockView.label(size: 22, weight: .semibold, alpha: 0.9)
    private let timeLabel = LockView.label(size: 112, weight: .semibold, alpha: 0.82)
    private var clockTimer: Timer?

    // 주 화면 전용
    private(set) var passwordField: NSSecureTextField?
    private var fieldContainer: NSView?
    private var hintLabel: NSTextField?
    private var biometricHolder: NSView?
    #if DEBUG
    private let debugLabel = LockView.label(size: 11, weight: .medium, alpha: 0.6)
    #endif

    private static let avatarDiameter: CGFloat = 76
    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("MMMMdEEEE")
        return f
    }()
    static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        let uses12h = (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
        f.dateFormat = uses12h ? "h:mm" : "H:mm"
        return f
    }()

    init(frame: NSRect, isPrimary: Bool) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor

        backgroundLayer.contentsGravity = .resizeAspectFill
        backgroundLayer.backgroundColor = NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.2, alpha: 1).cgColor
        dimLayer.backgroundColor = NSColor.black.withAlphaComponent(0.12).cgColor
        layer?.addSublayer(backgroundLayer)
        layer?.addSublayer(dimLayer)

        buildClock()
        if isPrimary { buildLogin() }
        #if DEBUG
        debugLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(debugLabel)
        NSLayoutConstraint.activate([
            debugLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            debugLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
        ])
        #endif
        tick()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backgroundLayer.frame = bounds
        dimLayer.frame = bounds
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        clockTimer?.invalidate()
        guard window != nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        clockTimer = timer
    }

    func stop() {
        clockTimer?.invalidate()
        clockTimer = nil
    }

    /// dimmed: 사진 배경은 글자가 잘 보이게 살짝 어둡게 해요. 단색은 고른 색 그대로 보여 줘요.
    func setBackground(_ image: CGImage?, dimmed: Bool = true) {
        guard let image else { return }
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        backgroundLayer.contents = image
        dimLayer.isHidden = !dimmed
        CATransaction.commit()
    }

    // MARK: - 시계

    private func buildClock() {
        timeLabel.font = NSFont.systemFont(ofSize: 112, weight: .semibold).rounded()
        let stack = NSStackView(views: [dateLabel, timeLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = -6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: max(60, bounds.height * 0.07)),
        ])
        for label in [dateLabel, timeLabel] {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
            shadow.shadowBlurRadius = 12
            label.shadow = shadow
        }
    }

    private func tick() {
        let now = Date()
        dateLabel.stringValue = LockView.dateFormatter.string(from: now)
        timeLabel.stringValue = LockView.timeFormatter.string(from: now)
    }

    #if DEBUG
    func setDebugText(_ text: String) { debugLabel.stringValue = text }
    #endif

    // MARK: - 로그인 영역

    private func buildLogin() {
        let avatar = NSImageView(image: UserProfile.avatar(diameter: LockView.avatarDiameter * 2))
        avatar.imageScaling = .scaleProportionallyUpOrDown
        avatar.translatesAutoresizingMaskIntoConstraints = false
        avatar.wantsLayer = true
        avatar.shadow = {
            let s = NSShadow(); s.shadowColor = NSColor.black.withAlphaComponent(0.25); s.shadowBlurRadius = 10; return s
        }()

        let name = LockView.label(size: 15, weight: .semibold, alpha: 0.95)
        name.stringValue = UserProfile.displayName

        let container = NSView()
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.2).cgColor
        container.layer?.cornerRadius = 14
        container.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
        container.layer?.borderWidth = 0.5
        container.translatesAutoresizingMaskIntoConstraints = false

        let field = NSSecureTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = .white
        field.font = .systemFont(ofSize: 13)
        field.alignment = .left
        field.placeholderAttributedString = NSAttributedString(string: String(localized: "Enter Password"), attributes: [
            .foregroundColor: NSColor.white.withAlphaComponent(0.6),
            .font: NSFont.systemFont(ofSize: 13),
        ])
        field.target = self
        field.action = #selector(submit)
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(field)

        let hint = LockView.label(size: 12, weight: .medium, alpha: 0.7)
        hint.stringValue = String(localized: "Enter Password")

        let holder = NSView()
        holder.translatesAutoresizingMaskIntoConstraints = false
        holder.isHidden = true

        let stack = NSStackView(views: [avatar, name, container, holder, hint])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.setCustomSpacing(14, after: avatar)
        stack.setCustomSpacing(14, after: name)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            avatar.widthAnchor.constraint(equalToConstant: LockView.avatarDiameter),
            avatar.heightAnchor.constraint(equalToConstant: LockView.avatarDiameter),
            container.widthAnchor.constraint(equalToConstant: 196),
            container.heightAnchor.constraint(equalToConstant: 28),
            field.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
            field.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            field.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            holder.widthAnchor.constraint(equalToConstant: 44),
            holder.heightAnchor.constraint(equalToConstant: 44),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -max(72, bounds.height * 0.09)),
        ])

        passwordField = field
        fieldContainer = container
        hintLabel = hint
        biometricHolder = holder
    }

    @objc private func submit() {
        guard let field = passwordField, !field.stringValue.isEmpty else { return }
        delegate?.lockView(self, didSubmitPassword: field.stringValue)
    }

    func focusPassword() {
        guard let field = passwordField else { return }
        window?.makeFirstResponder(field)
    }

    func setVerifying(_ verifying: Bool) {
        passwordField?.isEnabled = !verifying
        if !verifying { focusPassword() }
    }

    func setHint(_ text: String) {
        hintLabel?.stringValue = text
    }

    /// 인라인 Touch ID 뷰를 이름 아래에 붙여요.
    func showBiometricView(_ view: NSView) {
        guard let holder = biometricHolder else { return }
        holder.subviews.forEach { $0.removeFromSuperview() }
        holder.addSubview(view)
        NSLayoutConstraint.activate([
            view.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
            view.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
            view.widthAnchor.constraint(lessThanOrEqualTo: holder.widthAnchor),
            view.heightAnchor.constraint(lessThanOrEqualTo: holder.heightAnchor),
        ])
        holder.isHidden = false
        setHint(String(localized: "Touch ID or Enter Password"))
    }

    func hideBiometricView(hint: String) {
        biometricHolder?.subviews.forEach { $0.removeFromSuperview() }
        biometricHolder?.isHidden = true
        setHint(hint)
    }

    /// 암호가 틀렸을 때 입력칸을 좌우로 흔들고 비워요.
    func rejectPassword() {
        passwordField?.stringValue = ""
        guard let layer = fieldContainer?.layer else { return }
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0, -14, 12, -10, 8, -5, 3, 0]
        shake.duration = 0.45
        shake.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(shake, forKey: "shake")
        setHint(String(localized: "Incorrect password"))
        NSSound.beep()
    }

    // MARK: - 기타

    override func keyDown(with event: NSEvent) {
        // 입력칸 밖에 포커스가 있을 때 타이핑하면 입력칸으로 보내요.
        if let field = passwordField, window?.firstResponder !== field.currentEditor() {
            focusPassword()
            field.currentEditor()?.keyDown(with: event)
            return
        }
        super.keyDown(with: event)
    }

    private static func label(size: CGFloat, weight: NSFont.Weight, alpha: CGFloat) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = NSColor.white.withAlphaComponent(alpha)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }
}
