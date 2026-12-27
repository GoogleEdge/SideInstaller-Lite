"""Patch the pinned idevice gateway, never accept an EOF as success by itself."""
from pathlib import Path
path = Path("Dependencies/minimuxer/DeviceGateway/idevice/IdeviceGateway.swift")
source = path.read_text()
signature = 'private func syncInstallProvisioningProfile(profile: Data) throws {'
raise_error = r'throw IdeviceGatewayError(.serviceError, reason: "Failed to install profile, error: (\(msg))")'
assert source.count(signature) == source.count(raise_error) == 1

policy = r'''
import Foundation

enum ProfileReceipt {
    struct Interrupted: Error {
        let original: Error
    }
    static func install(send: () throws -> Void, contains: () throws -> Bool) throws {
        for attempt in 0...1 {
            do {
                try send()
                return
            } catch let pending as Interrupted {
                // Only replay after an independent read confirms absence.
                guard let present = try? contains() else { throw pending.original }
                if present { return }
                if attempt == 1 { throw pending.original }
            }
        }
    }
}
'''
implementation = r'''
    private func syncInstallProvisioningProfile(profile: Data) throws {
        try ProfileReceipt.install(send: {
            try self.sendSingleProfile(profile: profile)
        }, contains: {
            try self.containsExactProfile(profile)
        })
    }

    private func containsExactProfile(_ expected: Data) throws -> Bool {
        try verifyInitialized()
        return try performWithEitherService(
            connectRP: misagent_connect_rsd,
            connectLockdown: misagent_connect,
            cleanup: misagent_client_free,
            serviceName: "misagent"
        ) { client in
            var items: UnsafeMutablePointer<UnsafeMutablePointer<UInt8>?>? = nil
            var lengths: UnsafeMutablePointer<Int>? = nil
            var count = 0
            if let err = misagent_copy_all(client, &items, &lengths, &count) {
                idevice_error_free(err)
                throw IdeviceGatewayError(.serviceError, reason: "Profile readback failed")
            }
            let malformed = IdeviceGatewayError(.serviceError, reason: "Invalid profile inventory")
            guard count >= 0 else { throw malformed }
            guard let items = items, let lengths = lengths else {
                if count == 0 { return false }
                throw malformed
            }
            defer { misagent_free_profiles(items, lengths, count) }
            for i in 0..<count {
                guard let pointer = items[i], lengths[i] > 0 else { throw malformed }
                if lengths[i] == expected.count && Data(bytes: pointer, count: lengths[i]) == expected {
                    return true
                }
            }
            return false
        }
    }

    private func sendSingleProfile(profile: Data) throws {'''
replacement = r'''let original = IdeviceGatewayError(.serviceError, reason: "Failed to install profile, error: (\(msg))")
                        if self.pairingFileType == .lockdown &&
                            (msg.contains("UnexpectedEof") || msg.contains("close_notify") || msg.contains("ConnectionReset")) {
                            throw ProfileReceipt.Interrupted(original: original)
                        }
                        throw original'''
path.write_text(source.replace(signature, implementation).replace(raise_error, replacement) + "\n" + policy)
Path("receipt-tests.swift").write_text(policy + r'''
enum Failure: Error { case disconnect, refused }
func check(_ outcomes: [Int], _ reads: [Bool?], _ success: Bool) {
    var n = 0, r = 0
    do {
        try ProfileReceipt.install(send: {
            defer { n += 1 }
            if outcomes[n] == 1 { throw ProfileReceipt.Interrupted(original: Failure.disconnect) }
            if outcomes[n] == 2 { throw Failure.refused }
        }, contains: {
            defer { r += 1 }
            guard let value = reads[r] else { throw Failure.refused }
            return value
        })
        precondition(success)
    } catch { precondition(!success && error is Failure) }
    precondition(n == outcomes.count && r == reads.count)
}
check([0], [], true)
check([2], [], false)
check([1], [true], true)
check([1], [nil], false)
check([1, 0], [false], true)
check([1, 1], [false, true], true)
check([1, 1], [false, false], false)
check([1, 2], [false], false)
print("8 profile receipt checks passed")
''')
