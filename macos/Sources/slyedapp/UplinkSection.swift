import SwiftUI

struct UplinkSection: View {
	@ObservedObject var model: Model
	@ObservedObject private var uplink = Uplink.shared
	@State private var token = ""

	static func matches(_ query: String) -> Bool {
		let hay = "tunnel ngrok android phone device devices log in out pairing code qr address remote local network outside"
		return query.lowercased().split(separator: " ").allSatisfy { hay.contains($0) }
	}

	var state: (String, Color) {
		uplink.live ? (uplink.url.isEmpty ? "on, this network only" : "on, this network and outside", Ink.good) : uplink.starting ? ("starting", Ink.warn) : ("off", Ink.dim)
	}

	func tile<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
		HStack(spacing: 6) { content() }
			.padding(.horizontal, 8).padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
			.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.tile))
			.padding(.bottom, 2)
	}

	func label<Detail: View>(_ title: String, @ViewBuilder _ detail: () -> Detail) -> some View {
		VStack(alignment: .leading, spacing: 1) {
			Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
			detail().font(.system(size: 11)).foregroundStyle(Ink.dim)
		}
	}

	var power: some View {
		tile {
			label("Tunnel") {
				HStack(spacing: 5) {
					Lamp(tint: state.1, lit: uplink.live || uplink.starting)
					Text(state.0).lineLimit(1).truncationMode(.middle)
				}
				.foregroundStyle(state.1)
			}
			Spacer(minLength: 6)
			Toggle("", isOn: Binding(get: { uplink.live || uplink.starting }, set: { $0 ? uplink.start() : uplink.stop() })).labelsHidden().toggleStyle(.switch).cursor(.pointingHand).controlSize(.mini)
				.tip("Serve this Mac to the Android app on this network, and through ngrok when ngrok is logged in")
		}
	}

	var entry: some View {
		tile {
			label("ngrok authtoken, optional") { Text("for reaching this Mac from outside this network; handed to ngrok, not kept by Slyed" + (uplink.live ? "; turn the tunnel off and on to use it" : "")) }
			Spacer(minLength: 6)
			SecureField("", text: $token)
				.textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12, design: .monospaced))
				.padding(.horizontal, 6).padding(.vertical, 3).frame(width: 220)
				.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.well))
				.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(Ink.line, lineWidth: 1))
				.onSubmit(login)
				.tip("The ngrok authtoken")
			Pill(title: "Log in", on: false, action: login).disabled(uplink.busy || token.isEmpty).tip("slyed tunnel login")
		}
	}

	func address(_ title: String, _ held: String) -> some View {
		tile {
			label(title) { Text(held).font(.system(size: 12, design: .monospaced)).lineLimit(1).truncationMode(.middle) }
			Spacer(minLength: 6)
			Icon(name: "doc.on.doc", tip: "Copy the address") { copied(held) }
		}
		.contentShape(Rectangle()).onTapGesture { copied(held) }.cursor(.pointingHand)
	}

	var pairing: some View {
		tile {
			VStack(alignment: .leading, spacing: 6) {
				label("Pairing code") { Text("logs one device in, once") }
				if uplink.code.isEmpty {
					Text("No code to show: used, expired or made elsewhere").font(.system(size: 11)).foregroundStyle(Ink.warn)
				} else {
					Text(uplink.code).font(.system(size: 28, weight: .semibold, design: .monospaced)).textSelection(.enabled).cursor(.iBeam)
					TimelineView(.periodic(from: .now, by: 1)) { clock in
						let left = max(0, Int(uplink.until - clock.date.timeIntervalSince1970))
						Text(String(format: "%d:%02d left", left / 60, left % 60)).font(.system(size: 11)).monospacedDigit().foregroundStyle(Ink.dim)
					}
				}
				Pill(title: "New code", on: false) { uplink.pair() }.disabled(uplink.busy).tip("slyed tunnel pair")
			}
			Spacer(minLength: 6)
			if !uplink.code.isEmpty {
				Matrix(url: uplink.url, local: uplink.local, code: uplink.code)
			}
		}
	}

	func device(_ device: Paired) -> some View {
		tile {
			label(device.name) { Text("logged in " + (device.at?.formatted(date: .abbreviated, time: .shortened) ?? "at an unknown time")) }
			Spacer(minLength: 6)
			Pill(title: "Log out", on: false) { uplink.forget(device.name) }.disabled(uplink.busy).tip("Log " + device.name + " out")
		}
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			power
			if !uplink.fault.isEmpty {
				tile {
					Image(systemName: "exclamationmark.triangle").font(.system(size: 11)).foregroundStyle(Ink.bad)
					Text(uplink.fault).font(.system(size: 11)).foregroundStyle(Ink.bad).textSelection(.enabled).cursor(.iBeam).fixedSize(horizontal: false, vertical: true)
				}
			}
			if uplink.live {
				if !uplink.local.isEmpty {
					address("On this network", uplink.local)
				}
				if !uplink.url.isEmpty {
					address("From outside", uplink.url)
				}
				pairing
			}
			ForEach(uplink.devices) { device($0) }
			if uplink.url.isEmpty, !uplink.starting {
				entry
			}
		}
		.task {
			while !Task.isCancelled {
				uplink.read()
				try? await Task.sleep(for: .seconds(1))
			}
		}
	}

	func login() {
		guard !token.isEmpty else { return }
		uplink.login(token)
		token = ""
	}

	func copied(_ held: String) {
		copy(held)
		model.status = "the address is copied"
	}
}
