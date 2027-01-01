import AppKit
import Core
import SwiftUI

struct Legend: View {
	static let width: CGFloat = 264
	static let tones = (Drawing.forms.map(\.2) + Drawing.others).reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }

	static func tone(_ number: Int) -> Color {
		number > 0 ? Color(nsColor: Sheet.tone(tones[(number - 1) % tones.count])) : Ink.dim
	}

	static func chips(_ tags: [String], _ size: CGFloat = 9.5) -> some View {
		HStack(spacing: 2) {
			ForEach(tags, id: \.self) { tag in
				Text(tag).font(.system(size: size, weight: .medium)).foregroundStyle(Ink.fg).lineLimit(1)
					.padding(.horizontal, 4).background(Capsule().fill(Ink.lift)).overlay(Capsule().strokeBorder(Ink.accent.opacity(0.6), lineWidth: 1))
			}
		}
	}

	@ObservedObject var studio: Studio
	let chart: Design.Chart
	let selected: Int
	let show: ([Int], Int) -> Void
	let link: (Design.Hop) -> Void
	@State private var title = ""
	@FocusState private var typing: Bool
	@FocusState private var searching: Bool
	@State private var filtering = false

	func head(_ text: String) -> some View {
		Text(text.uppercased()).font(.system(size: 10, weight: .medium)).tracking(0.6).foregroundStyle(Ink.dim).padding(.top, 4)
	}

	func row<Content: View>(_ on: Bool, _ tip: String, _ action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) -> some View {
		Hover { over in
			content()
				.padding(.horizontal, 5).padding(.vertical, 2)
				.frame(maxWidth: .infinity, alignment: .leading)
				.background(RoundedRectangle(cornerRadius: Ink.row).fill(on ? Ink.chosen : over ? Ink.hover : Color.clear))
				.contentShape(Rectangle())
				.cursor(.pointingHand)
				.onTapGesture(perform: action)
		}
		.tip(tip)
	}

	func number(_ text: String) -> some View {
		Text(text).font(.system(size: 11)).monospacedDigit().foregroundStyle(Ink.dim).frame(width: 20, alignment: .trailing)
	}

	func field(_ keep: @escaping (String) -> Void) -> some View {
		TextField("name", text: $title).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12))
			.padding(.horizontal, 4).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.well))
			.focused($typing)
			.onSubmit {
				let next = title.trimmingCharacters(in: .whitespacesAndNewlines)
				studio.naming = ""
				keep(next)
			}
			.onExitCommand { studio.naming = "" }
			.onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { typing = true } }
	}

	func search() {
		filtering = true
		studio.hunting = false
		DispatchQueue.main.async { searching = true }
	}

	func rename(_ key: String, _ name: String) {
		title = name
		studio.naming = key
	}

	@ViewBuilder func tagger(_ on: Tagging) -> some View {
		if studio.tagging == on {
			Tagger(studio: studio, on: on)
		}
	}

	@ViewBuilder func flowRow(_ flow: Design.Flow) -> some View {
		row(studio.lit.contains(flow.number), "Show only \(flow.name); ⌘ click adds it to what is shown", { studio.isolate(flow.number, NSEvent.modifierFlags.contains(.command)) }) {
			HStack(spacing: 6) {
				number("\(flow.number)")
				RoundedRectangle(cornerRadius: Ink.chip).fill(Legend.tone(flow.number)).frame(width: 9, height: 9)
				VStack(alignment: .leading, spacing: 0) {
					if studio.naming == "flow \(flow.number)" {
						field { if !$0.isEmpty, $0 != flow.name { studio.change(["flow", "rename", String(flow.number), $0]) } }
					} else {
						Text(flow.name).font(.system(size: 12)).foregroundStyle(Ink.fg).lineLimit(1)
					}
					Text("\(flow.screens.count) screens · \(flow.steps.count) steps").font(.system(size: 10)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1)
					if !flow.tags.isEmpty { Legend.chips(flow.tags) }
				}
			}
		}
		.contextMenu {
			Button("Show Only This") { studio.isolate(flow.number, false) }
			Button(studio.lit.contains(flow.number) ? "Take It Out of the Shown" : "Show It Too") { studio.isolate(flow.number, true) }
			Button("Rename") { rename("flow \(flow.number)", flow.name) }
			Button("Tags…") { studio.tagging = Tagging(kind: .flow, id: flow.number, listed: true) }
			Button("Delete") { studio.change(["flow", "drop", String(flow.number)]) }
			Divider()
			Button("Derive the Flows from the Links Again") { studio.change(["flow", "reset"]) }
		}
		tagger(Tagging(kind: .flow, id: flow.number, listed: true))
	}

	func restRow(_ count: Int) -> some View {
		row(studio.lit.contains(0), "Show only the screens in no flow", { studio.isolate(0, NSEvent.modifierFlags.contains(.command)) }) {
			HStack(spacing: 6) {
				number("–")
				RoundedRectangle(cornerRadius: Ink.chip).strokeBorder(Ink.dim, lineWidth: 1).frame(width: 9, height: 9)
				Text("No flow").font(.system(size: 12)).foregroundStyle(Ink.fg)
				Spacer(minLength: 4)
				Text("\(count) screens").font(.system(size: 10)).monospacedDigit().foregroundStyle(Ink.dim)
			}
		}
	}

	@ViewBuilder func groupRow(_ group: Design.Group) -> some View {
		row(group.screens.contains(selected), "Centre on group \(group.number); double click renames it", { show(group.screens, group.host) }) {
			HStack(spacing: 6) {
				number("\(group.number)")
				if studio.naming == "group \(group.number)" {
					field { if $0 != group.name { studio.change(["group", "rename", String(group.number), $0]) } }
				} else {
					Text(group.name).font(.system(size: 12)).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.middle)
				}
				Legend.chips(group.tags)
				Spacer(minLength: 4)
				if group.screens.count > 1 {
					Text(group.screens.count == 2 ? "1 state" : "\(group.screens.count - 1) states").font(.system(size: 10)).monospacedDigit().foregroundStyle(Ink.dim).fixedSize()
				}
			}
		}
		.contextMenu {
			Button("Rename") { rename("group \(group.number)", group.name) }
			Button("Tags…") { studio.tagging = Tagging(kind: .group, id: group.number, listed: true) }
		}
		tagger(Tagging(kind: .group, id: group.number, listed: true))
	}

	func counted(_ count: Int, _ noun: String) -> String? {
		count == 0 ? nil : count == 1 ? "1 " + noun : "\(count) " + noun + "s"
	}

	func tagRow(_ tag: Design.Tag) -> some View {
		let held: [String] = [counted(tag.screens.count, "screen"), counted(tag.groups.count, "group"), counted(tag.flows.count, "flow")].compactMap { $0 }
		return row(studio.marked.contains(tag.name), "Show only what is tagged \(tag.name); ⌘ click adds it to what is shown", { studio.mark(tag.name, NSEvent.modifierFlags.contains(.command)) }) {
			HStack(spacing: 6) {
				Image(systemName: "tag").font(.system(size: 10)).foregroundStyle(Ink.dim).frame(width: 20, alignment: .trailing)
				Text(tag.name).font(.system(size: 12)).foregroundStyle(Ink.fg).lineLimit(1)
				Spacer(minLength: 4)
				Text(held.joined(separator: " · ")).font(.system(size: 10)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1)
			}
		}
	}

	func flows(_ id: Int) -> [Design.Flow] {
		chart.flows.filter { $0.screens.contains(id) }
	}

	func screenRow(_ id: Int) -> some View {
		let held = flows(id).map { String($0.number) }
		return row(selected == id, "Centre on this screen and select it", { show([id], id) }) {
			HStack(spacing: 6) {
				Image(systemName: "iphone").font(.system(size: 10)).foregroundStyle(Ink.dim).frame(width: 20, alignment: .trailing)
				VStack(alignment: .leading, spacing: 0) {
					Text(Design.plain(chart.names[id] ?? "")).font(.system(size: 12)).foregroundStyle(Ink.fg).lineLimit(1).truncationMode(.middle)
					Text(held.isEmpty ? "in no flow" : "in flow " + held.joined(separator: ", ")).font(.system(size: 10)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1)
					if let tags = chart.tags[id], !tags.isEmpty { Legend.chips(tags) }
				}
			}
		}
	}

	func actionRow(_ hop: Design.Hop) -> some View {
		row(false, "Centre on this link and select it", { link(hop) }) {
			HStack(spacing: 6) {
				Image(systemName: "arrow.right").font(.system(size: 10)).foregroundStyle(Ink.dim).frame(width: 20, alignment: .trailing)
				VStack(alignment: .leading, spacing: 0) {
					Text(hop.label).font(.system(size: 12)).foregroundStyle(Ink.fg).lineLimit(1)
					Text(Design.base(chart.names[hop.from] ?? "") + " → " + Design.base(chart.names[hop.to] ?? "")).font(.system(size: 10)).foregroundStyle(Ink.dim).lineLimit(1).truncationMode(.middle)
				}
			}
		}
	}

	@ViewBuilder var listed: some View {
		if Design.matcher(studio.query) == nil {
			let tags = Design.tags(chart)
			if !tags.isEmpty {
				head("Tags \(tags.count)")
				ForEach(tags, id: \.name) { tagRow($0) }
			}
			head("Flows \(chart.flows.count)")
			ForEach(chart.flows, id: \.number) { flowRow($0) }
			if !chart.rest.isEmpty { restRow(chart.rest.count) }
			if !chart.groups.isEmpty {
				head("Groups \(chart.groups.count)")
				ForEach(chart.groups, id: \.number) { groupRow($0) }
			}
		} else {
			let found = studio.found(chart)
			if found.flows.isEmpty, found.screens.isEmpty, found.actions.isEmpty, found.groups.isEmpty {
				Text("No screen, action, flow or group matches.").font(.system(size: 11)).foregroundStyle(Ink.dim).padding(.top, 4)
			}
			if !found.flows.isEmpty {
				head("Flows \(found.flows.count)")
				ForEach(chart.flows.filter { found.flows.contains($0.number) }, id: \.number) { flowRow($0) }
			}
			if !found.screens.isEmpty {
				head("Screens \(found.screens.count)")
				ForEach(found.screens, id: \.self) { screenRow($0) }
			}
			if !found.actions.isEmpty {
				head("Actions \(found.actions.count)")
				ForEach(Array(found.actions.enumerated()), id: \.offset) { actionRow($0.element) }
			}
			if !found.groups.isEmpty {
				head("Groups \(found.groups.count)")
				ForEach(chart.groups.filter { found.groups.contains($0.number) }, id: \.number) { groupRow($0) }
			}
		}
	}

	var panel: some View {
		VStack(alignment: .leading, spacing: 6) {
			HStack(spacing: 7) {
				Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").font(.system(size: 12)).foregroundStyle(Ink.accent)
				Text("Flows").font(.system(size: 12, weight: .semibold))
				if studio.narrowed {
					Text("\(studio.lit.count + studio.marked.count) shown").font(.system(size: 11)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1)
				}
				Spacer(minLength: 4)
				if studio.narrowed {
					Icon(name: "xmark.circle", size: 10, tip: "Show the whole board again") { studio.widen() }
				}
				Icon(name: "line.3.horizontal.decrease.circle", on: filtering || !studio.query.isEmpty, size: 10, tip: "Filter the screens, actions, flows and groups by words or /regexp/") {
					if filtering {
						filtering = false
						studio.query = ""
					} else {
						search()
					}
				}
				Icon(name: "sidebar.left", size: 10, tip: "Fold the flows away") { studio.folded = true }
			}
			.padding(.horizontal, 10)
			if filtering || !studio.query.isEmpty || studio.hunting {
			HStack(spacing: 4) {
				TextField("Find words or /regexp/", text: $studio.query)
					.textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12))
					.focused($searching)
					.onSubmit {
						if let first = studio.found(chart).screens.first { studio.step(first) }
					}
					.onAppear { if studio.hunting { search() } }
					.tip("Screen names, the screens in code, action, flow and group names, tags and comments, words or /regexp/; return opens the first screen")
				if !studio.query.isEmpty {
					Icon(name: "xmark", size: 9, tip: "Clear the search") { studio.query = "" }
				}
			}
			.padding(.horizontal, 8).padding(.vertical, 3)
			.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.well))
			.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(Ink.line, lineWidth: 1))
			.padding(.horizontal, 10)
			}
			ScrollView {
				LazyVStack(alignment: .leading, spacing: 1) { listed }
					.frame(maxWidth: .infinity, alignment: .leading)
					.padding(.horizontal, 10).padding(.bottom, selected > 0 ? 0 : 10)
			}
			if selected > 0, let name = chart.names[selected] {
				let held = flows(selected)
				VStack(alignment: .leading, spacing: 3) {
					head(Design.plain(name) + (held.isEmpty ? " is in no flow" : " is in"))
					if !held.isEmpty {
						ScrollView(.horizontal, showsIndicators: false) {
							HStack(spacing: 4) {
								ForEach(held, id: \.number) { flow in
									Pill(title: "\(flow.number) \(flow.name)", on: studio.lit.contains(flow.number)) { studio.isolate(flow.number, NSEvent.modifierFlags.contains(.command)) }
								}
							}
						}
					}
				}
				.padding(.horizontal, 10).padding(.bottom, 10)
			}
		}
		.padding(.top, 10)
		.onChange(of: studio.hunting) { _, on in if on { search() } }
		.frame(width: Legend.width)
		.frame(maxHeight: .infinity, alignment: .top)
	}

	var body: some View {
		Group {
			if studio.folded {
				Icon(name: "sidebar.left", size: 11, tip: "Flows: \(chart.flows.count), and the groups and their search") { studio.folded = false }.padding(3)
			} else {
				panel
			}
		}
		.foregroundStyle(Ink.fg)
		.background(RoundedRectangle(cornerRadius: Ink.group).fill(Ink.slab))
		.overlay(RoundedRectangle(cornerRadius: Ink.group).strokeBorder(Ink.line, lineWidth: 1))
	}
}
