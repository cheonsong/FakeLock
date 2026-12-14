import AppKit
import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import OpenDirectory

enum PasswordVerifier {
    /// OpenDirectory로 현재 사용자의 로그인 암호를 검증해요. 메인 스레드를 막지 않게 백그라운드에서 돌려요.
    static func verify(_ password: String, completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let ok: Bool
            do {
                let node = try ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeAuthentication))
                let record = try node.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil)
                try record.verifyPassword(password)
                ok = true
            } catch {
                ok = false
            }
            DispatchQueue.main.async { completion(ok) }
        }
    }
}

/// Touch ID 한 번의 시도. `LAAuthenticationView`를 잠금 창 안에 넣어 시스템 팝업 없이 인식해요.
final class BiometricSession {
    enum Outcome { case success, fallback(String) }

    private let context = LAContext()
    private(set) var view: NSView?
    private var finished = false

    var isAvailable: Bool {
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
    }

    init() {
        context.localizedFallbackTitle = ""
    }

    /// 창에 붙일 인라인 Touch ID 뷰. 이 뷰가 컨텍스트에 연결돼 있으면 evaluatePolicy가 시스템 팝업을 띄우지 않아요.
    func makeView() -> NSView {
        let authView = LAAuthenticationView(context: context, controlSize: .large)
        authView.translatesAutoresizingMaskIntoConstraints = false
        view = authView
        return authView
    }

    func start(completion: @escaping (Outcome) -> Void) {
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                               localizedReason: "잠금을 해제하려면 Touch ID를 사용하세요") { [weak self] success, error in
            DispatchQueue.main.async {
                guard let self, !self.finished else { return }
                self.finished = true
                if success {
                    completion(.success)
                } else {
                    let code = (error as? LAError)?.code
                    NSLog("FakeLock: Touch ID 실패 %@", String(describing: error))
                    switch code {
                    case .biometryLockout: completion(.fallback("Touch ID가 잠겼어요. 암호를 입력하세요"))
                    case .appCancel, .systemCancel: completion(.fallback("암호 입력"))
                    default: completion(.fallback("암호 입력"))
                    }
                }
            }
        }
    }

    func cancel() {
        finished = true
        context.invalidate()
    }
}
