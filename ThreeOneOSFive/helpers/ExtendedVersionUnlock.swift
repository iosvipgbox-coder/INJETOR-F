import Foundation

/// Compatibilidade estendida encaminhada à política central do app.
/// Mantém uma única fonte de verdade para as faixas suportadas.
enum ExtendedVersionUnlock {
    static let extendedIOS18Range = ExploitSupportPolicy.verifiedIOS18Range
    static let extendedIOS26Range = ExploitSupportPolicy.verifiedIOS26Range
    static let extendedIOS27Range = ExploitSupportPolicy.verifiedIOS27Range

    /// Libera somente as versões aceitas pela política central, sem gate por build.
    static func isUnlocked(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        ExploitSupportPolicy.isSupported(
            major: major,
            minor: minor,
            patch: patch,
            build: build
        )
    }

    static func displaySummary() -> String {
        "iOS 18 \(extendedIOS18Range), iOS 26 \(extendedIOS26Range), iOS 27 \(extendedIOS27Range)"
    }
}
