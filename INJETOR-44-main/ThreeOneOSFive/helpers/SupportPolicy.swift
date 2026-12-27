import Foundation

enum ExploitSupportPolicy {
    // Ranges de versões verificadas para exibição no UI
    static let verifiedIOS16Range = "16.0–16.7.x"
    static let verifiedIOS17Range = "17.0–17.7.x"
    static let verifiedIOS18Range = "18.0–18.7.9"
    static let verifiedIOS26Range = "26.0–26.7.2"
    static let verifiedIOS27Range = "27.0–27.3.1"

    static let gameBundleIDs = ["com.dts.freefireth"]

    // MARK: - Diagnostic Context

    struct SupportDiagnostic {
        let isSupported: Bool
        let requiresRemote: Bool
        let rejectionReason: String?
        let context: [String: String]
    }

    static func diagnosticDecision(
        major: Int,
        minor: Int,
        patch: Int,
        build: String,
        bundleIDs: [String] = []
    ) -> SupportDiagnostic {
        let versionString = "\(major).\(minor).\(patch)"
        var context: [String: String] = [
            "ios_version": versionString,
            "build": build,
            "bundles": bundleIDs.joined(separator: ",")
        ]

        // 1. Seleção da rota local por versão, sem whitelist de builds.
        if prefersWorseQuery(major: major, minor: minor, patch: patch) {
            context["route"] = "local_worse_query"
            return SupportDiagnostic(
                isSupported: true,
                requiresRemote: false,
                rejectionReason: nil,
                context: context
            )
        }

        // 3. Verificação de Versões Antigas Suportadas
        if isLegacySupported(major: major, minor: minor, patch: patch) {
            context["route"] = "local_legacy"
            return SupportDiagnostic(
                isSupported: true,
                requiresRemote: false,
                rejectionReason: nil,
                context: context
            )
        }

        // 4. Versões iOS 27 fora do intervalo publicado.
        if major == 27 {
            context["rejection"] = "version_outside_supported_range"
            return SupportDiagnostic(
                isSupported: false,
                requiresRemote: false,
                rejectionReason: "Version \(versionString) is outside the supported iOS 27 range",
                context: context
            )
        }

        // 5. Versão Desconhecida
        context["rejection"] = "unknown_version"
        return SupportDiagnostic(
            isSupported: false,
            requiresRemote: false,
            rejectionReason: "unknown_ios_version:\(versionString)",
            context: context
        )
    }

    // MARK: - Public API

    /// Retorna true se a versão usa o backend local worse_query.
    /// A seleção é baseada na versão, não no build.
    static func prefersWorseQuery(major: Int, minor: Int, patch: Int) -> Bool {
        guard major >= 0, minor >= 0, patch >= 0 else { return false }

        // Toda a faixa publicada do iOS 27 usa worse_query, em qualquer build.
        if major == 27 {
            return minor < 3 || (minor == 3 && patch <= 1)
        }
        
        // iOS 26: backend atual mantido; as versões sem worse_query seguem
        // pela rota legada dentro do intervalo publicado.
        if major == 26 {
            return (minor == 6 && patch >= 2) || (minor == 7 && patch == 2)
        }
        
        // iOS 18: O teste exige !route(18, 7, 1)
        if major == 18 {
            return false
        }
        
        // iOS 17: O teste exige !route(17, 7, 1)
        if major == 17 {
            return false
        }
        
        // Outras versões (16.x)
        return false
    }

    /// Retorna true se a versão é suportada localmente.
    static func isSupported(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        let diag = diagnosticDecision(major: major, minor: minor, patch: patch, build: build)
        return diag.isSupported
    }

    /// Retorna true se a versão REQUER o caminho remoto (AirLift)
    static func requiresAirLift(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        let diag = diagnosticDecision(major: major, minor: minor, patch: patch, build: build)
        return diag.requiresRemote
    }

    // MARK: - Path Validation

    static func normalizedAccessPath(_ path: String) -> String? {
        guard path.hasPrefix("/"), !path.utf8.contains(0) else { return nil }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        if components.contains(where: { $0 == "." || $0 == ".." }) {
            return nil
        }
        let normalized = path.hasPrefix("/private/") ? String(path.dropFirst("/private".count)) : path
        return normalized
    }

    static func applicationContainerRoot(for path: String) -> String? {
        guard let normalized = normalizedAccessPath(path) else { return nil }
        let prefix = "/var/mobile/Containers/Data/Application/"
        guard normalized.hasPrefix(prefix) else { return nil }
        let suffix = normalized.dropFirst(prefix.count)
        let components = suffix.split(separator: "/", omittingEmptySubsequences: false)
        guard let uuidComponent = components.first,
              UUID(uuidString: String(uuidComponent)) != nil else {
            return nil
        }
        return prefix + String(uuidComponent)
    }

    static func allowsIOS273GameGrant(bundleID: String?, path: String) -> Bool {
        guard let bundleID, gameBundleIDs.contains(bundleID),
              let normalized = normalizedAccessPath(path) else { return false }
        
        let prefix = "/var/mobile/Containers/Data/Application/"
        guard normalized.hasPrefix(prefix) else { return false }
        
        let suffix = normalized.dropFirst(prefix.count)
        let components = suffix.split(separator: "/", omittingEmptySubsequences: false)
        
        guard let uuidComponent = components.first,
              UUID(uuidString: String(uuidComponent)) != nil else {
            return false
        }
        
        for (index, component) in components.enumerated() {
            if index > 0 && !component.isEmpty {
                return false
            }
        }
        
        return true
    }

    // MARK: - Legacy Support

    static let verifiedIOS27Builds: [(beta: Int, publicBeta: Int?, build: String)] = [
        (1, nil, "24A5355c"),
        (2, nil, "24A5370h"),
        (3, 1, "24A5380h"),
        (4, 2, "24A5390f")
    ]

    static func iOS27BetaNumber(for build: String) -> Int? {
        verifiedIOS27Builds.first { $0.build == build }?.beta
    }

    static func iOS27PublicBetaNumber(for build: String) -> Int? {
        verifiedIOS27Builds.first { $0.build == build }?.publicBeta
    }

    static func supportsKernelExploit(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }

        if major == 17 {
            return minor <= 7
        }

        if major == 18 {
            return minor < 7 || (minor == 7 && patch <= 9)
        }

        return false
    }

    private static func isLegacySupported(major: Int, minor: Int, patch: Int) -> Bool {
        guard major >= 0, minor >= 0, patch >= 0 else { return false }
        if major == 16 {
            return minor <= 7
        }
        if major == 26 {
            return minor < 7 || (minor == 7 && patch <= 2)
        }
        return supportsKernelExploit(major: major, minor: minor, patch: patch)
    }
}
