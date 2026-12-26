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

	public static func usage(_ fed: String) -> (account: String, meters: [(id: String, pct: Double)]) {
		guard let active = (Base.parse(fed)?["accounts"] as? [Json] ?? []).first(where: { $0["active"] as? Bool == true }) else { return ("", []) }
		let account = (active["name"] as? String ?? "") + ((active["email"] as? String).map { " · " + $0 } ?? "")
		return (account, [("5h", "five"), ("7d", "seven"), ("fable", "fable")].compactMap { label, key in
			((active[key] as? Json)?["pct"] as? Double).map { (label, $0) }
		})
	}

	public static func active() -> String {
		(Base.json(Base.config)["oauthAccount"] as? Json)?["emailAddress"] as? String ?? ""
	}
}
