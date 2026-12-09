import Foundation
import LocalAuthentication

public enum SidegramFaceID: String {
    case gift = "Sidegram.FaceIDForGifts"
    case accountSwitch = "Sidegram.FaceIDForAccountSwitch"

    public var isEnabled: Bool {
        return UserDefaults.standard.bool(forKey: self.rawValue)
    }

    public func setEnabled(_ enabled: Bool, completion: @escaping () -> Void) {
        self.authenticate { success in
            if success {
                UserDefaults.standard.set(enabled, forKey: self.rawValue)
            }
            completion()
        }
    }

    public func authorize(onDenied: (() -> Void)? = nil, _ action: @escaping () -> Void) {
        guard self.isEnabled else {
            action()
            return
        }
        self.authenticate { success in
            if success {
                action()
            } else {
                onDenied?()
            }
        }
    }

    private func authenticate(completion: @escaping (Bool) -> Void) {
        let context = LAContext()
        context.localizedFallbackTitle = ""
        let policy = LAPolicy.deviceOwnerAuthenticationWithBiometrics
        guard context.canEvaluatePolicy(policy, error: nil), context.biometryType == .faceID else {
            completion(false)
            return
        }
        let reason: String
        switch self {
        case .gift:
            reason = "Подтвердите действие с защитой подарков в Sidegram"
        case .accountSwitch:
            reason = "Подтвердите действие с защитой переключения аккаунтов в Sidegram"
        }
        context.evaluatePolicy(policy, localizedReason: reason) { [context] success, _ in
            DispatchQueue.main.async {
                context.invalidate()
                completion(success)
            }
        }
    }
}
