import Foundation

/// The keychain items Slyed keeps for its own sources, and the Claude account the machine is signed in to.
public enum Accounts {
	public static func secret(_ service: String, _ account: String? = nil) -> String? {
		let found = Base.run("/usr/bin/security", ["find-generic-password", "-s", service] + (account.map { ["-a", $0] } ?? []) + ["-w"])
		return found.code == 0 ? found.out.trimmingCharacters(in: .newlines) : nil
	}

	@discardableResult
	public static func keep(_ service: String, _ account: String, _ value: String) -> Bool {
		let hex = Data(value.utf8).map { String(format: "%02x", $0) }.joined()
		for _ in 0..<3 {
			Base.run("/usr/bin/security", ["-i"], input: "add-generic-password -U -a \"\(account)\" -s \"\(service)\" -X \(hex)\n")
			if secret(service, account) == value {
				return true
			}
		}
		return false
	}

	public static func active() -> String {
		(Base.json(Base.config)["oauthAccount"] as? Json)?["emailAddress"] as? String ?? ""
	}
}
