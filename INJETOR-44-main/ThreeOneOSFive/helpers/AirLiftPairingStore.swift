// AirLiftPairingStore.swift
// Persistência do arquivo de emparelhamento (pairing) no Keychain.
// O arquivo .mobiledevicepairing vem da conclusão do pairable-host ou da
// importação manual e é persistido para reutilizar nas sessões seguintes.

import Foundation
import Security
import CryptoKit

final class AirLiftPairingStore {
    static let shared = AirLiftPairingStore()

    private let service = "com.apple.mobile.MobileHouseArrest.airlift"
    private let pairingKey = "airlift.pairing.file"
    private let pinKey = "airlift.pairing.pin"
    private let hostAltIRKKey = "airlift.pairing.host_alt_irk"
    private let pairingFingerprintKey = "airlift.pairing.fingerprint"

    private init() {}

    // MARK: - Pairing file (binary plist / .mobiledevicepairing)

    func savePairingFile(_ data: Data, hostAltIRK: Data? = nil) -> Bool {
        if let hostAltIRK, hostAltIRK.count != 16 {
            log("airlift: rejected host altIRK with unexpected length \(hostAltIRK.count)")
            return false
        }
        
        // NOVO: Valida a integridade antes de salvar
        guard validatePairingFile(data) else {
            log("airlift: rejected pairing file failed integrity validation")
            return false
        }
        
        let status = upsert(data, account: pairingKey)
        if status != errSecSuccess {
            log("airlift: Keychain save pairing file failed: \(status)")
            return false
        }
        
        // NOVO: Salva o fingerprint do pairing file
        let fingerprint = Data(SHA256.hash(data: data))
        let fingerprintStatus = upsert(fingerprint, account: pairingFingerprintKey)
        if fingerprintStatus != errSecSuccess {
            log("airlift: Keychain save pairing fingerprint failed: \(fingerprintStatus)")
            // Não falha o save se o fingerprint falhar, mas loga
        }
        
        if let hostAltIRK {
            let irkStatus = upsert(hostAltIRK, account: hostAltIRKKey)
            if irkStatus != errSecSuccess {
                log("airlift: Keychain save host altIRK failed: \(irkStatus)")
                return false
            }
        }
        log("airlift: pairing file saved to Keychain (\(data.count) bytes)")
        return true
    }

    private func upsert(_ data: Data, account: String) -> OSStatus {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return updateStatus }
        guard updateStatus == errSecItemNotFound else { return updateStatus }

        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(item as CFDictionary, nil)
        if addStatus == errSecDuplicateItem {
            return SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        }
        return addStatus
    }

    func loadPairingFile() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: pairingKey,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            log("airlift: no pairing file in Keychain (status=\(status))")
            return nil
        }
        
        // NOVO: Valida a integridade do arquivo carregado
        guard validatePairingFile(data) else {
            log("airlift: pairing file loaded from Keychain but failed integrity validation")
            return nil
        }
        
        // NOVO: Verifica se o fingerprint mudou
        if let currentFingerprint = loadPairingFingerprint(),
           !currentFingerprint.equals(Data(SHA256.hash(data: data))) {
            log("airlift: pairing file fingerprint mismatch. File may have been modified.")
            // Não falha o load, mas loga para diagnóstico
        }
        
        log("airlift: pairing file loaded from Keychain (\(data.count) bytes)")
        return data
    }
    
    /// NOVO: Carrega o fingerprint do pairing file
    func loadPairingFingerprint() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: pairingFingerprintKey,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return data
    }

    func deletePairingFile() {
        for account in [pairingKey, hostAltIRKKey, pairingFingerprintKey] {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account
            ]
            SecItemDelete(query as CFDictionary)
        }
        log("airlift: pairing file, host altIRK, and fingerprint deleted from Keychain")
    }

    func loadHostAltIRK() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: hostAltIRKKey,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, data.count == 16 else { return nil }
        return data
    }

    var hasPairingFile: Bool {
        loadPairingFile() != nil
    }
    
    /// NOVO: Retorna um diagnóstico estruturado do estado do pairing
    func pairingDiagnostic() -> [String: Any] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: pairingKey,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        var diagnostic: [String: Any] = [
            "has_pairing_file": status == errSecSuccess,
            "keychain_status": status
        ]
        
        if status == errSecSuccess, let data = result as? Data {
            diagnostic["pairing_file_size"] = data.count
            diagnostic["pairing_file_valid"] = validatePairingFile(data)
            if let fingerprint = loadPairingFingerprint() {
                diagnostic["fingerprint_matches"] = fingerprint.equals(Data(SHA256.hash(data: data)))
            } else {
                diagnostic["fingerprint_matches"] = false
            }
        }
        
        return diagnostic
    }

    // Pairing bytes intentionally survive app reinstalls. This marker does not:
    // it makes recovery UI appear only after this installation confirmed a connection.
    private let confirmedConnectionKey = "pairing.confirmed.connection.this.installation"
    private let pairingRecoveryKey = "pairing.reset.recovery.available.after.pairing"

    var hasConfirmedConnectionForThisInstallation: Bool {
        UserDefaults.standard.bool(forKey: confirmedConnectionKey)
    }

    /// Once a device that was natively unsupported has paired successfully,
    /// keep the reset control available after the pairing is cleared.
    var hasPersistentResetRecoveryAfterPairing: Bool {
        UserDefaults.standard.bool(forKey: pairingRecoveryKey) ||
        UserDefaults.standard.bool(forKey: "pairing.reset.recovery.available.ios27")
    }

    func markConnectionConfirmedForThisInstallation() {
        UserDefaults.standard.set(true, forKey: confirmedConnectionKey)
        let v = AppInfo.versionTuple
        if !ExploitSupportPolicy.isSupported(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        ) {
            UserDefaults.standard.set(true, forKey: pairingRecoveryKey)
        }
    }

    func clearConnectionConfirmationForThisInstallation() {
        UserDefaults.standard.removeObject(forKey: confirmedConnectionKey)
        // Do not clear iOS27RecoveryKey: the reset control must remain visible.
    }

    // MARK: - PIN (optional, for re-pairing reference)

    func savePIN(_ pin: String) {
        let data = Data(pin.utf8)
        let status = upsert(data, account: pinKey)
        if status != errSecSuccess {
            log("airlift: Keychain save PIN failed: \(status)")
        }
    }

    func loadPIN() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: pinKey,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Temp file for FFI (rp_pairing_file_read expects a path)

    /// Writes the pairing data to a temp file and returns the path.
    /// The caller is responsible for deleting it after use.
    func tempFilePath(for data: Data) -> String? {
        let tempDir = FileManager.default.temporaryDirectory
        let fileName = "airlift_pairing_\(UUID().uuidString).mobiledevicepairing"
        let path = tempDir.appendingPathComponent(fileName).path
        do {
            try data.write(to: URL(fileURLWithPath: path), options: .atomic)
            return path
        } catch {
            log("airlift: failed to write temp pairing file: \(error)")
            return nil
        }
    }
    
    // MARK: - Integrity Validation
    
    /// NOVO: Valida a integridade do pairing file.
    /// O pairing file do iOS é um plist binário. Verificamos se é um plist válido
    /// e se contém as chaves mínimas esperadas.
    private func validatePairingFile(_ data: Data) -> Bool {
        guard !data.isEmpty else {
            log("airlift: pairing file is empty")
            return false
        }
        
        // Tenta decodificar como PropertyList
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
            log("airlift: pairing file is not a valid PropertyList")
            return false
        }
        
        guard let dict = plist as? [String: Any] else {
            log("airlift: pairing file is not a dictionary")
            return false
        }
        
        // Verifica chaves mínimas de um pairing file válido
        // O par de chaves exatas pode variar, mas "PairingRecord" ou similar é comum
        let requiredKeys = ["PairingRecord", "PairingID", "PairingVersion"]
        let hasRequiredKey = requiredKeys.contains { dict[$0] != nil }
        
        guard hasRequiredKey else {
            log("airlift: pairing file missing required keys. Keys found: \(dict.keys.joined(separator: ", "))")
            return false
        }
        
        return true
    }
}
