import Testing
@testable import Core

private let token = "ghp_" + "a1B2c3D4e5F6g7H8i9J0"
private let assigned = "API" + "_KEY=" + "q7Rz9mWk2LpX"

@Test func aSecretShapeOrAnAssignedSecretInALineIsHeld() {
	for line in ["let a = \"\(token)\"", "key: sk-ant-" + "a1B2c3D4e5F6g7H8", "xoxb-" + "1234567890-abcdef", "id = AKIA" + "ABCDEFGHIJKLMNOP", "-----BEGIN RSA PRIVATE " + "KEY-----", assigned, "export DB_PASSWORD=\"" + "s3cr3t pass\"", "my_token=" + "hunter"] {
		#expect(Secrets.held(line), "\(line)")
	}
}

@Test func aPlaceholderAReferenceAndPlainCodeAreNotHeld() {
	for line in ["API_KEY=", "API_KEY=\"\"", "API_KEY=changeme", "API_KEY=<your key>", "TOKEN=$OTHER", "TOKEN=\"${TOKEN}\"", "PASSWORD=your-password", "token=token", "token=self.token", "TOKEN=process.env.TOKEN", "token=secret(32)", "max_tokens=4096", "SECRET=xxxxxxxx # set me", "AKIA" + "IOSFODNN7EXAMPLE", "Authorization: Bearer $TOKEN", "let token = secret(32)", "PATH=/usr/bin", "task-0123456789abcdefgh"] {
		#expect(!Secrets.held(line), "\(line)")
	}
}

@Test func theScanNamesTheFileAndTheLineOfEachAddedSecretAndNeverTheValue() {
	let diff = """
	diff --git a/conf/one.sh b/conf/one.sh
	index 1..2 100644
	--- a/conf/one.sh
	+++ b/conf/one.sh
	@@ -3,0 +4,3 @@ head
	+plain
	+++ not a header
	+\(assigned)
	@@ -9 +12 @@
	-\(assigned)
	+clean
	diff --git a/two words.txt b/two words.txt
	--- /dev/null
	+++ b/two words.txt\t
	@@ -0,0 +1 @@
	+\(token)
	"""
	#expect(Secrets.scan(diff) == ["conf/one.sh:6", "two words.txt:1"])
}

@Test func anEnvFileIsToldFromItsSample() {
	for path in [".env", "a/.env.local", "prod.env", ".env.production"] { #expect(Secrets.environment(path), "\(path)") }
	for path in [".env.example", "a/.env.sample", ".env.template", "env.swift", ".envrc"] { #expect(!Secrets.environment(path), "\(path)") }
}
