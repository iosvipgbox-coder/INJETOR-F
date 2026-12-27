import Foundation

// MARK: - Extensions for Helpers & Pattern Matching

// 1. Helper para AppInfo
// Adiciona versionString estático. Se você já tem essa propriedade no AppInfo original, remova esta extensão.
extension AppInfo {
    static var versionString: String {
        let info = Bundle.main.infoDictionary
        if let version = info?["CFBundleShortVersionString"] as? String {
            return version
        }
        // Fallback usando o tuple existente
        let tuple = AppInfo.versionTuple
        return "\(tuple.major).\(tuple.minor).\(tuple.patch)"
    }
}

// 2. Helper para PatchPackageError
// Permite usar: where error.isTargetAppUnavailable
extension PatchPackageError {
    var isTargetAppUnavailable: Bool {
        if case .targetAppUnavailable = self { return true }
        return false
    }
}

enum DevicePatchService {
    static let operationQueue = DispatchQueue(label: "device.patch.operations", qos: .userInitiated)
    private static let transactionLock = NSRecursiveLock()

    // MARK: - Public API

    static func apply(project: PatchProject) throws -> PatchTransactionReceipt {
        transactionLock.lock()
        defer { transactionLock.unlock() }
        let connectionGate = AirLiftConnectionCheckGate.patchScope()
        defer { connectionGate.clear() }

        // 1. Decisão de Rota: Local vs Remoto
        let useRemote = shouldUseRemoteRoute()
        
        if useRemote {
            // FIX: Usando AppInfo.versionString (estático) em vez de AppInfo().versionString
            log("patch activation: routing to REMOTE (AirTraffic) - iOS \(AppInfo.versionString) detected as requiring remote or unstable local")
            return try applyRemote(project: project)
        }

        // 2. Tentativa Local com Fallback
        do {
            log("patch activation: routing to LOCAL (worse_query)")
            let bundleIDs = orderedBundleIdentifiers(in: project)
            return try withResolvedContainers(bundleIDs: bundleIDs) { roots in
                try PatchTransaction.apply(
                    project: project,
                    backupRoot: try PatchProjectLibrary.backupRootURL(),
                    containerResolver: { bundleID in
                        guard let root = roots[bundleID] else {
                            throw PatchPackageError.targetAppUnavailable(bundleID)
                        }
                        return root
                    }
                )
            }
        } catch let error as PatchPackageError where error.isTargetAppUnavailable {
            // FIX: Usando helper isTargetAppUnavailable em vez de error.code
            log("patch activation: local path failed (sandbox/unavailable). Falling back to REMOTE.")
            return try applyRemote(project: project)
        } catch {
            throw error
        }
    }

    static func restore(
        receipt: PatchTransactionReceipt,
        allowModifiedPatchedFiles: Bool = false
    ) throws {
        transactionLock.lock()
        defer { transactionLock.unlock() }
        let connectionGate = AirLiftConnectionCheckGate.patchScope()
        defer { connectionGate.clear() }

        switch receipt.backend {
        case .airTraffic:
            log("patch restore: using REMOTE backend (AirTraffic)")
            if AirLiftTransport.shared.state != .connected {
                guard AirLiftTransport.shared.connectWithRecovery(pin: nil, attempts: 8) else {
                    throw AirLiftTransportError.tunnelUnavailable
                }
            }
            try AirTrafficPatchTransaction.restore(
                receipt: receipt,
                allowModifiedPatchedFiles: allowModifiedPatchedFiles
            )
            
        case .airLift:
            log("patch restore: using REMOTE backend (AirLift)")
            guard AirLiftTransport.shared.ensureConnectionForOperation(attempts: 8) else {
                throw AirLiftTransportError.tunnelUnavailable
            }
            try AirLiftPatchTransaction.restore(
                receipt: receipt,
                allowModifiedPatchedFiles: allowModifiedPatchedFiles
            )
            
        case .local:
            log("patch restore: using LOCAL backend")
            let bundleIDs = try PatchTransaction.requiredBundleIdentifiers(for: receipt)
            do {
                try withResolvedContainers(bundleIDs: bundleIDs) { roots in
                    try PatchTransaction.restore(
                        receipt: receipt,
                        containerResolver: { bundleID in
                            guard let root = roots[bundleID] else {
                                throw PatchPackageError.targetAppUnavailable(bundleID)
                            }
                            return root
                        },
                        allowModifiedPatchedFiles: allowModifiedPatchedFiles
                    )
                }
            } catch {
                log("patch restore: local restore failed. Attempting REMOTE fallback.")
                try AirTrafficPatchTransaction.restore(
                    receipt: receipt,
                    allowModifiedPatchedFiles: allowModifiedPatchedFiles
                )
            }
        }
    }

    static func latestReceipt(projectID: UUID) -> PatchTransactionReceipt? {
        transactionLock.lock()
        defer { transactionLock.unlock() }
        guard let backupRoot = try? PatchProjectLibrary.backupRootURL() else { return nil }

        return [
            PatchTransaction.latestReceipt(projectID: projectID, backupRoot: backupRoot),
            AirLiftPatchTransaction.latestReceipt(projectID: projectID, backupRoot: backupRoot),
            AirTrafficPatchTransaction.latestReceipt(projectID: projectID, backupRoot: backupRoot)
        ]
        .compactMap { $0 }
        .max { $0.createdAt < $1.createdAt }
    }

    struct RecoveryResult {
        var restoredIDs: Set<UUID> = []
        var remainingIDs: Set<UUID> = []
        var failures: [String] = []
        var restoredTransactions = 0
    }

    static func pendingReceipts() -> [PatchTransactionReceipt] {
        transactionLock.lock()
        defer { transactionLock.unlock() }
        guard let root = try? PatchProjectLibrary.backupRootURL(),
              let projects = try? FileManager.default.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
              ) else { return [] }
        var receipts: [PatchTransactionReceipt] = []
        for directory in projects {
            guard let id = UUID(uuidString: directory.lastPathComponent) else { continue }
            receipts.append(contentsOf: [
                PatchTransaction.latestReceipt(projectID: id, backupRoot: root),
                AirLiftPatchTransaction.latestReceipt(projectID: id, backupRoot: root),
                AirTrafficPatchTransaction.latestReceipt(projectID: id, backupRoot: root)
            ].compactMap { $0 })
        }
        return receipts.sorted { $0.createdAt > $1.createdAt }
    }

    static func discardResolvedJournals() {
        transactionLock.lock()
        defer { transactionLock.unlock() }
        guard let root = try? PatchProjectLibrary.backupRootURL() else { return }
        do {
            let entries = try FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            for entry in entries {
                try? FileManager.default.removeItem(at: entry)
            }
            log("recovery: resolved journals discarded by full reset")
        } catch {
            log("recovery: could not discard resolved journals: \(error.localizedDescription)")
        }
    }

    static func restorePendingOriginals(reconnect: Bool, projectIDs: Set<UUID>? = nil) -> RecoveryResult {
        transactionLock.lock()
        defer { transactionLock.unlock() }
        let connectionGate = AirLiftConnectionCheckGate.patchScope()
        defer { connectionGate.clear() }
        var result = RecoveryResult()
        
        if reconnect && requiresAirLiftForCurrentDevice {
            guard AirLiftPairingStore.shared.hasPairingFile,
                  AirLiftTransport.shared.connectWithRecovery(pin: nil, attempts: 8) else {
                result.remainingIDs = Set(pendingReceipts().map(\.projectID))
                result.failures = ["Não foi possível reconectar. Ative o LocalDevVPN e tente novamente."]
                return result
            }
        }
        
        if reconnect && requiresAirLiftForCurrentDevice {
            do {
                try AirTrafficPatchTransaction.restoreFixedGameOriginalsDirectly()
                result.restoredTransactions += 1
                log("recovery: originais FF restaurados diretamente pelos caminhos fornecidos")
            } catch {
                log("recovery: restauração direta indisponível; usando journals: \(error.localizedDescription)")
            }
        }
        
        var blockedProjects: Set<UUID> = []
        var processedTransactions: Set<UUID> = []
        while true {
            let candidates = pendingReceipts().filter {
                (projectIDs == nil || projectIDs!.contains($0.projectID)) &&
                !blockedProjects.contains($0.projectID) && !processedTransactions.contains($0.id)
            }
            guard let receipt = candidates.first else { break }
            processedTransactions.insert(receipt.id)
            do {
                try restore(receipt: receipt, allowModifiedPatchedFiles: true)
                result.restoredTransactions += 1
                result.restoredIDs.insert(receipt.projectID)
            } catch {
                blockedProjects.insert(receipt.projectID)
                result.failures.append(error.localizedDescription)
                log("recovery: preserving failed journal \(receipt.id): \(error.localizedDescription)")
                break
            }
        }
        result.remainingIDs = Set(pendingReceipts().filter {
            projectIDs == nil || projectIDs!.contains($0.projectID)
        }.map(\.projectID))
        result.restoredIDs.subtract(result.remainingIDs)
        return result
    }

    static func forceOriginalForCurrentBackend(bundleID: String) throws {
        if !WorseQueryAccess.isRequired {
            guard AirLiftTransport.shared.connectWithRecovery(pin: nil, attempts: 5) else {
                throw AirLiftTransportError.tunnelUnavailable
            }
            try AirTrafficPatchTransaction.forceFixedGameOriginal(bundleID: bundleID)
            return
        }
        transactionLock.lock()
        defer { transactionLock.unlock() }
        guard let entry = FixedGameOriginalStore.directEntries.first(where: { $0.bundleID == bundleID }) else {
            throw PatchPackageError.restoreFailed
        }
        try withResolvedContainers(bundleIDs: [bundleID]) { roots in
            guard let root = roots[bundleID] else { throw PatchPackageError.restoreFailed }
            let target = try PatchPathValidator.resolveContainedTargetURL(relativePath: entry.relativePath, containerRoot: root)
            let staging = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: staging) }
            try entry.data.write(to: staging, options: .atomic)
            _ = try FileReplacementService.replace(target: target, with: staging)
            guard try Data(contentsOf: target) == entry.data else { throw PatchPackageError.restoreFailed }
        }
    }

    static func verifyDirectFileAccess(bundleID: String) throws {
        guard WorseQueryAccess.isRequired else { throw PatchPackageError.targetAppUnavailable(bundleID) }
        try withResolvedContainers(bundleIDs: [bundleID]) { _ in () }
    }

    // MARK: - Private Helpers & Diagnostics

    private static var requiresAirLiftForCurrentDevice: Bool {
        let version = AppInfo.versionTuple
        return ExploitSupportPolicy.requiresAirLift(
            major: version.major,
            minor: version.minor,
            patch: version.patch,
            build: AppInfo.osBuild
        )
    }
    
    private static func shouldUseRemoteRoute() -> Bool {
        let version = AppInfo.versionTuple

        // iOS 27 uses the app-owned worse_query route on the same iPhone.
        // Do not force AirLift/RemotePairing here: that path requires an
        // external pairable host and cannot be completed by the client alone.
        if version.major >= 27 { return false }

        return requiresAirLiftForCurrentDevice
    }

    private static func orderedBundleIdentifiers(in project: PatchProject) -> [String] {
        project.allBundleIdentifiers
    }

    private static func withResolvedContainers<T>(
        bundleIDs: [String],
        operation: ([String: URL]) throws -> T
    ) throws -> T {
        var roots: [String: URL] = [:]
        var leases: [Int64] = []
        defer { leases.forEach { worse_query_release($0) } }

        for bundleID in bundleIDs {
            if WorseQueryAccess.isRequired && !ExploitSupportPolicy.gameBundleIDs.contains(bundleID) {
                log("container resolution: bundle \(bundleID) not in supported game list")
                throw PatchPackageError.targetAppUnavailable(bundleID)
            }
            
            guard let path = ContainerStore.resolveAppContainerPath(bundleID: bundleID),
                  ContainerStore.isApplicationContainerPath(path) else {
                log("container resolution: failed to resolve path for \(bundleID)")
                throw PatchPackageError.targetAppUnavailable(bundleID)
            }
            
            roots[bundleID] = PatchPathValidator.canonicalFileURL(
                URL(fileURLWithPath: path, isDirectory: true)
            )
            
            if WorseQueryAccess.isRequired {
                let attempt = WorseQueryAccess.grantWithDiagnostics(path: path, bundleID: bundleID)
                guard let lease = attempt.handle else {
                    log("container resolution: worse_query lease failed for \(bundleID). Codes: \(attempt.codes)")
                    throw WorseQueryAccess.AccessFailure(codes: attempt.codes)
                }
                leases.append(lease)
                try GameFileAccessProbe.verify(containerRoot: roots[bundleID]!)
            }
        }
        return try operation(roots)
    }
    
    // MARK: - Remote Application Logic (FIX: Correção da assinatura)
    
    private static func applyRemote(project: PatchProject) throws -> PatchTransactionReceipt {
        log("patch activation: applying via REMOTE (AirTraffic)")
        
        // Garante conexão
        guard AirLiftTransport.shared.ensureConnectionForOperation(attempts: 8) else {
            throw AirLiftTransportError.tunnelUnavailable
        }
        
        // FIX: Adicionado backupRoot obrigatório
        let backupRoot = try PatchProjectLibrary.backupRootURL()
        return try AirTrafficPatchTransaction.apply(project: project, backupRoot: backupRoot)
    }

    private static func log(_ message: String) {
        #if DEBUG
        print("[DevicePatchService] \(message)")
        #endif
    }
}
