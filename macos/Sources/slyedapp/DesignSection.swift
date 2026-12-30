import AppKit
import SwiftUI
import Chrome

struct DesignSection: View {
	@ObservedObject var model: Model
	@ObservedObject var studio: Studio
	@StateObject private var sight = Sight()

	func chip(_ text: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
		Text(text).font(.system(size: 9.5, weight: .medium)).foregroundStyle(on ? Color.white : Ink.dim)
			.padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(on ? Ink.accent : Ink.well)).fixedSize()
			.contentShape(Capsule()).cursor(.pointingHand).onTapGesture(perform: action)
	}

	func swatches(_ palette: [String], _ size: Double = 12) -> some View {
		HStack(spacing: 2) {
			ForEach(palette, id: \.self) { hex in
				RoundedRectangle(cornerRadius: Ink.chip).fill(Look.tone(hex)).frame(width: size, height: size).tip(hex)
			}
		}
	}

	func cell(_ at: Int, _ shot: Shot) -> some View {
		let current = at == studio.at
		let held = studio.current?.takes[shot.id] != nil
		return VStack(alignment: .leading, spacing: 3) {
			Plate(db: studio.store, id: shot.id, side: Plate.side(shot, studio.zoom * 1.5))
				.aspectRatio(Double(max(shot.width, 1)) / Double(max(shot.height, 1)), contentMode: .fit)
				.frame(maxWidth: .infinity)
				.clipped()
				.clipShape(RoundedRectangle(cornerRadius: Ink.row))
				.overlay {
					if !shot.page.isEmpty {
						VStack(spacing: 4) {
							Image(systemName: "globe").font(.system(size: 18))
							Text(shot.name).font(.system(size: 11)).lineLimit(1)
						}
						.foregroundStyle(Ink.dim).padding(.horizontal, 6)
					}
				}
				.overlay(alignment: .topLeading) {
					Text("\(at + 1)").font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(Color.white)
						.padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(Color.black.opacity(0.55))).padding(4)
				}
				.overlay(alignment: .topTrailing) {
					if held {
						Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(Ink.accent).padding(4).tip("In " + (studio.current?.name ?? "the concept"))
					}
				}
				.overlay(alignment: .bottomTrailing) {
					if !shot.pins.isEmpty {
						Label("\(shot.pins.count)", systemImage: "pin").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Color.white)
							.padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(Color.black.opacity(0.55))).padding(4)
					}
				}
				.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(studio.picked.contains(shot.id) ? Ink.accent : current ? Ink.accent.opacity(0.6) : Ink.line, lineWidth: studio.picked.contains(shot.id) ? 2 : 1))
			swatches(shot.palette, 9)
			if !shot.note.isEmpty {
				Text(shot.note).font(.system(size: 10)).foregroundStyle(Ink.dim).lineLimit(2)
			}
		}
		.contentShape(Rectangle())
		.onTapGesture(count: 2) {
			studio.at = at
			studio.opened = shot.id
			studio.region = nil
		}
		.cursor(.pointingHand).onTapGesture {
			studio.at = at
			if NSEvent.modifierFlags.contains(.command) {
				if studio.picked.contains(shot.id) { studio.picked.remove(shot.id) } else { studio.picked.insert(shot.id) }
			} else {
				studio.picked = [shot.id]
			}
		}
		.tip(shot.name + "  \(shot.width)×\(shot.height)")
		.contextMenu { Gate(model: model, kind: "image", target: String(shot.id), title: "image \(at + 1)") }
	}

	var grid: some View {
		ScrollViewReader { proxy in
			ScrollView {
				if studio.shown.isEmpty {
					Text("No image on this board. Drop images or urls here, paste one, pick files, or let an agent run slyed design add.").font(.system(size: 12)).foregroundStyle(Ink.dim).frame(maxWidth: .infinity, alignment: .leading)
				}
				LazyVGrid(columns: [GridItem(.adaptive(minimum: studio.zoom, maximum: studio.zoom * 2), spacing: 8, alignment: .top)], alignment: .leading, spacing: 8) {
					ForEach(Array(studio.shown.enumerated()), id: \.element.id) { at, shot in
						cell(at, shot).id(at)
					}
				}
				.background(Thin())
			}
			.scrollIndicators(.visible)
			.onChange(of: studio.at) { _, at in
				withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(at, anchor: .center) }
			}
		}
		.onDrop(of: [.fileURL, .url, .image], isTargeted: nil) { providers in
			studio.drop(providers)
			return true
		}
	}

	var large: some View {
		let shot = studio.shots.first { $0.id == studio.opened }
		return GeometryReader { box in
			let ratio = Double(shot?.width ?? 1) / Double(max(shot?.height ?? 1, 1))
			let wide = min(box.size.width, box.size.height * ratio)
			let tall = wide / ratio
			ZStack(alignment: .topLeading) {
				if let shot, !shot.page.isEmpty, let leaf = studio.leaf(shot, studio.live) {
					Web(view: leaf).id(shot.id).frame(width: wide, height: tall)
				} else {
					Plate(db: studio.store, id: studio.opened, full: true).frame(width: wide, height: tall)
				}
				ForEach(shot?.pins ?? []) { pin in
					Rectangle().strokeBorder(pin.tint, lineWidth: pin.tool == "marker" ? 0 : 2)
						.background(pin.tool == "marker" ? Ink.warn.opacity(0.35) : pin.tint.opacity(0.12))
						.frame(width: max(8, pin.frame.width * wide), height: max(8, pin.frame.height * tall))
						.overlay(alignment: .topLeading) {
							Text(pin.task > 0 ? "\(pin.n) · #\(pin.task)" : "\(pin.n)").font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(Color.white).padding(.horizontal, 4).background(Capsule().fill(pin.tint)).offset(x: -6, y: -8)
						}
						.offset(x: pin.frame.minX * wide, y: pin.frame.minY * tall)
						.tip("\(pin.n) \(pin.status)" + (pin.task > 0 ? ", task \(pin.task)" : "") + ": \(pin.text)")
				}
				if let region = studio.region {
					Rectangle().strokeBorder(Ink.accent, style: StrokeStyle(lineWidth: studio.tool == "marker" ? 0 : 2, dash: [5, 3]))
						.background(studio.tool == "marker" ? Ink.warn.opacity(0.35) : Color.clear)
						.frame(width: region.width * wide, height: region.height * tall)
						.offset(x: region.minX * wide, y: region.minY * tall)
				}
			}
			.frame(width: wide, height: tall)
			.contentShape(Rectangle()).cursor(studio.live ? .arrow : .crosshair)
			.gesture(DragGesture(minimumDistance: 4).onChanged { drag in
				let a = CGPoint(x: min(max(drag.startLocation.x / wide, 0), 1), y: min(max(drag.startLocation.y / tall, 0), 1))
				let b = CGPoint(x: min(max(drag.location.x / wide, 0), 1), y: min(max(drag.location.y / tall, 0), 1))
				studio.region = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
			}, including: studio.live ? .subviews : .all)
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.overlay(alignment: .bottomLeading) {
			HStack(spacing: 4) {
				ForEach(studio.joins.filter { $0.to == studio.opened }, id: \.from) { join in
					chip("← " + (studio.shots.first { $0.id == join.from }?.name ?? String(join.from)), false) { step(join.from) }
				}
				ForEach(studio.joins.filter { $0.from == studio.opened }, id: \.to) { join in
					chip((join.label.isEmpty ? studio.shots.first { $0.id == join.to }?.name ?? String(join.to) : join.label) + " →", true) { step(join.to) }
				}
			}
			.padding(2)
		}
		.overlay(alignment: .topTrailing) {
			HStack(spacing: 2) {
				Icon(name: "rectangle.dashed", on: !studio.live && studio.tool == "box", tip: "Select a region and comment on it") { mark("box", shot) }
				Icon(name: "highlighter", on: !studio.live && studio.tool == "marker", tip: "Highlight a spot and comment on it") { mark("marker", shot) }
				if shot?.page.isEmpty == false {
					Icon(name: "hand.point.up.left", on: studio.live, tip: "Use the page: click and type in it") {
						studio.live = true
						studio.region = nil
					}
				}
				Icon(name: "xmark", tip: "Back") {
					studio.opened = 0
					studio.region = nil
					studio.live = false
				}
			}
			.padding(2).background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.slab))
		}
		.onChange(of: studio.opened) { studio.live = false }
	}

	func step(_ image: Int) {
		studio.opened = image
		studio.region = nil
		studio.at = studio.shown.firstIndex { $0.id == image } ?? studio.at
	}

	func mark(_ tool: String, _ shot: Shot?) {
		if studio.live, let shot { studio.leaf(shot, false)?.settle() }
		studio.live = false
		studio.tool = tool
	}

	var boards: some View {
		ScrollView(.horizontal) {
			HStack(spacing: 4) {
				ForEach(studio.boards) { board in
					HStack(spacing: 3) {
						Image(systemName: board.kind == "screens" ? "rectangle.connected.to.line.below" : "photo.on.rectangle").font(.system(size: 9)).foregroundStyle(Ink.dim)
						chip(board.name, board.id == studio.board && ["grid", "flow", "findings"].contains(studio.part)) { studio.pick(board) }
					}
					.tip((board.kind == "screens" ? "Wireframe" : "Mood board") + " panel, \(board.images) images")
					.contextMenu {
						Button("Make It a Wireframe") { studio.panel(board.name, "wireframe") }.disabled(board.kind == "screens")
						Button("Make It a Mood Board") { studio.panel(board.name, "mood") }.disabled(board.kind != "screens")
					}
				}
				Menu {
					Button("New Wireframe Named by the Field") { studio.panel("", "wireframe") }
					Button("New Mood Board Named by the Field") { studio.panel("", "mood") }
				} label: {
					Image(systemName: "plus").font(.system(size: 10, weight: .semibold)).foregroundStyle(Ink.dim)
				}
				.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().cursor(.pointingHand).tip("A new panel, named by the field")
				Divider().frame(height: 12)
				chip("Code", studio.part == "canvas") { studio.part = "canvas"; studio.at = -1; studio.opened = 0 }.tip("The screens and components of this project as a graph, with the mood board images beside it")
				chip("Concepts", studio.part == "concepts") { studio.part = "concepts"; studio.opened = 0; studio.at = studio.concepts.isEmpty ? -1 : 0 }.tip("The concepts side by side, two to four compared")
				chip("Spec", studio.part == "spec") { studio.part = "spec"; studio.opened = 0 }.tip("The spec built from the chosen concept, live")
				Divider().frame(height: 12)
				TextField("Filter", text: $studio.filter).onSubmit {
					if let first = studio.shown.first { step(first.id) }
				}
				.textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 11)).frame(width: 120)
					.padding(.horizontal, 5).padding(.vertical, 1).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.well))
					.tip("Show only the images whose name or screen holds these words; return opens the first")
			}
		}
		.scrollIndicators(.hidden)
		.fixedSize(horizontal: false, vertical: true)
	}

	var findings: some View {
		ScrollViewReader { proxy in
			ScrollView {
				VStack(alignment: .leading, spacing: 4) {
					if studio.pins.isEmpty {
						Text("No finding on this board. Double click an image or page, select or highlight the spot, write the comment in the field and save it as a task.").font(.system(size: 12)).foregroundStyle(Ink.dim)
					}
					ForEach(Array(studio.pins.enumerated()), id: \.element.id) { at, pin in
						let current = at == studio.at
						HStack(alignment: .top, spacing: 8) {
							Plate(db: studio.store, id: pin.image).frame(width: 56, height: 40).clipShape(RoundedRectangle(cornerRadius: Ink.chip))
							VStack(alignment: .leading, spacing: 2) {
								HStack(spacing: 6) {
									Image(systemName: pin.mark).font(.system(size: 11)).foregroundStyle(pin.tint)
									Text("\(pin.n)").font(.system(size: 12, weight: .bold)).monospacedDigit()
									Text(pin.status == "present" ? "still present" : pin.status == "partial" ? "partly resolved" : pin.status).font(.system(size: 11)).foregroundStyle(pin.tint)
									Text("round \(pin.round)").font(.system(size: 10)).foregroundStyle(Ink.dim)
										if pin.task > 0 {
											Text("task \(pin.task)").font(.system(size: 10)).foregroundStyle(Ink.accent)
										}
								}
								Text(pin.text).font(.system(size: 12))
							}
							Spacer(minLength: 0)
						}
						.padding(6)
						.background(RoundedRectangle(cornerRadius: Ink.row).fill(current ? Ink.chosen : Ink.tile))
						.overlay(RoundedRectangle(cornerRadius: Ink.row).strokeBorder(current ? Ink.accent.opacity(0.6) : Ink.line, lineWidth: 1))
						.contentShape(Rectangle())
						.cursor(.pointingHand).onTapGesture { studio.at = at }
						.onTapGesture(count: 2) {
							studio.at = at
							studio.opened = pin.image
							studio.part = "grid"
						}
						.id(at)
					}
				}
				.frame(maxWidth: .infinity, alignment: .leading)
				.background(Thin())
			}
			.scrollIndicators(.visible)
			.onChange(of: studio.at) { _, at in
				withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(at, anchor: .center) }
			}
		}
	}

	var concepts: some View {
		ScrollView(.horizontal) {
			HStack(alignment: .top, spacing: 8) {
				if studio.concepts.isEmpty {
					Text("No concept yet. Write a name in the field and press + to make one; accept an image on the grid to put it in the concept in focus.").font(.system(size: 12)).foregroundStyle(Ink.dim)
				}
				ForEach(studio.compared) { one in
					let at = studio.concepts.firstIndex { $0.id == one.id } ?? 0
					let current = at == studio.at
					VStack(alignment: .leading, spacing: 6) {
						HStack(spacing: 6) {
							Text("\(at + 1)").font(.system(size: 12, weight: .bold)).monospacedDigit()
							Text(one.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
							if one.chosen {
								Label("chosen", systemImage: "checkmark.seal.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(Ink.good)
							}
							Spacer(minLength: 2)
							Image(systemName: studio.compare.contains(one.id) ? "rectangle.split.2x1.fill" : "rectangle.split.2x1").font(.system(size: 11)).foregroundStyle(studio.compare.contains(one.id) ? Ink.accent : Ink.dim)
								.contentShape(Rectangle()).cursor(.pointingHand).onTapGesture {
									if studio.compare.contains(one.id) { studio.compare.remove(one.id) } else if studio.compare.count < 4 { studio.compare.insert(one.id) }
								}
								.tip("Compare side by side, two to four")
						}
						swatches(one.palette, 16)
						ForEach(one.takes.keys.sorted(), id: \.self) { image in
							HStack(alignment: .top, spacing: 6) {
								Plate(db: studio.store, id: image).frame(width: 64, height: 46).clipShape(RoundedRectangle(cornerRadius: Ink.chip))
								VStack(alignment: .leading, spacing: 3) {
									Text(studio.shots.first { $0.id == image }?.name ?? "image \(image)").font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1)
									HStack(spacing: 3) {
										ForEach(Studio.takes, id: \.self) { take in
											let on = one.takes[image]?.contains(take) == true
											chip(take, on) {
												var next = one.takes[image] ?? []
												if on { next.removeAll { $0 == take } } else { next.append(take) }
												studio.take(one.id, image, next)
											}
										}
									}
								}
							}
						}
					}
					.padding(8)
					.frame(width: 300, alignment: .topLeading)
					.background(RoundedRectangle(cornerRadius: Ink.group).fill(current ? Ink.chosen : Ink.tile))
					.overlay(RoundedRectangle(cornerRadius: Ink.group).strokeBorder(one.chosen ? Ink.good.opacity(0.7) : current ? Ink.accent.opacity(0.6) : Ink.line, lineWidth: 1))
					.contentShape(Rectangle())
					.cursor(.pointingHand).onTapGesture {
						studio.at = at
						studio.concept = one.id
					}
				}
			}
			.background(Thin())
		}
		.scrollIndicators(.visible)
	}

	func color(_ role: String) -> Binding<Color> {
		Binding(get: { Look.tone(studio.look.colors[role] ?? "#808080") }, set: { studio.look.colors[role] = Look.hex($0) })
	}

	func ratio(_ title: String, _ base: Binding<String>, _ ratio: Binding<Double>) -> some View {
		HStack(spacing: 6) {
			Text(title).font(.system(size: 11)).foregroundStyle(Ink.dim).frame(width: 52, alignment: .leading)
			TextField("base", text: base).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12)).monospacedDigit().frame(width: 56)
				.padding(.horizontal, 5).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.well))
			Text("×").foregroundStyle(Ink.dim)
			TextField("ratio", value: ratio, format: .number.precision(.fractionLength(0...3))).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12)).monospacedDigit().frame(width: 48)
				.padding(.horizontal, 5).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.well))
		}
	}

	var spec: some View {
		let look = studio.look
		let unit = 13.0
		let type = Look.amount(look.type) * unit
		let gap = Look.amount(look.spacing) * unit
		let corner = Look.amount(look.radius) * type
		return HStack(alignment: .top, spacing: 12) {
			VStack(alignment: .leading, spacing: 6) {
				Text(studio.concepts.first { $0.chosen }.map { "From " + $0.name } ?? "Choose a concept first").font(.system(size: 12, weight: .semibold))
				ForEach(Look.roles, id: \.self) { role in
					HStack(spacing: 6) {
						ColorPicker("", selection: color(role), supportsOpacity: false).labelsHidden().frame(width: 30).cursor(.pointingHand)
						Text(role).font(.system(size: 11)).frame(width: 70, alignment: .leading)
						Text(look.colors[role] ?? "").font(.system(size: 11, design: .monospaced)).foregroundStyle(Ink.dim)
					}
				}
				HStack(spacing: 6) {
					Text("family").font(.system(size: 11)).foregroundStyle(Ink.dim).frame(width: 52, alignment: .leading)
					TextField("family", text: $studio.look.family).textFieldStyle(.plain).cursor(.iBeam).font(.system(size: 12)).padding(.horizontal, 5).background(RoundedRectangle(cornerRadius: Ink.chip).fill(Ink.well))
				}
				ratio("type", $studio.look.type, $studio.look.typeRatio)
				ratio("radius", $studio.look.radius, $studio.look.radiusRatio)
				ratio("spacing", $studio.look.spacing, $studio.look.spacingRatio)
				Text("Bases are rem or em, scales are ratios; nothing is a pixel size.").font(.system(size: 11)).foregroundStyle(Ink.dim)
			}
			.frame(width: 260, alignment: .topLeading)
			VStack(alignment: .leading, spacing: gap * 0.75) {
				Text("Heading one").font(.custom(look.family, size: type * pow(look.typeRatio, 4))).fontWeight(.bold)
				Text("Heading two").font(.custom(look.family, size: type * pow(look.typeRatio, 3))).fontWeight(.semibold)
				Text("A paragraph at the base size, set in the family and colours of the spec, so the scale reads as it will in the app.").font(.custom(look.family, size: type)).foregroundStyle(Look.tone(look.colors["text"] ?? "#f2f2f2"))
				Text("Muted text a step down").font(.custom(look.family, size: type / look.typeRatio)).foregroundStyle(Look.tone(look.colors["muted"] ?? "#888888"))
				HStack(spacing: gap * 0.5) {
					Text("Primary").font(.custom(look.family, size: type)).foregroundStyle(Look.tone(look.colors["background"] ?? "#16171a"))
						.padding(.horizontal, gap).padding(.vertical, gap * 0.5).background(RoundedRectangle(cornerRadius: corner).fill(Look.tone(look.colors["accent"] ?? "#b4632f")))
					Text("Secondary").font(.custom(look.family, size: type)).foregroundStyle(Look.tone(look.colors["accent2"] ?? "#5a8fd6"))
						.padding(.horizontal, gap).padding(.vertical, gap * 0.5).overlay(RoundedRectangle(cornerRadius: corner).strokeBorder(Look.tone(look.colors["accent2"] ?? "#5a8fd6"), lineWidth: 1))
				}
				VStack(alignment: .leading, spacing: gap * 0.5) {
					Text("A surface").font(.custom(look.family, size: type * look.typeRatio)).fontWeight(.semibold)
					Text("Cards sit on the surface colour with the base radius.").font(.custom(look.family, size: type)).foregroundStyle(Look.tone(look.colors["muted"] ?? "#888888"))
				}
				.padding(gap).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: corner * look.radiusRatio).fill(Look.tone(look.colors["surface"] ?? "#222326")))
			}
			.foregroundStyle(Look.tone(look.colors["text"] ?? "#f2f2f2"))
			.padding(gap * 1.5)
			.frame(maxWidth: .infinity, alignment: .topLeading)
			.background(RoundedRectangle(cornerRadius: Ink.card).fill(Look.tone(look.colors["background"] ?? "#16171a")))
		}
	}

	var body: some View {
		let shot = studio.part == "grid" && studio.at >= 0 && studio.at < studio.shown.count ? studio.shown[studio.at] : nil
		let pin = studio.part == "findings" && studio.at >= 0 && studio.at < studio.pins.count ? studio.pins[studio.at] : nil
		let concept = studio.part == "concepts" && studio.at >= 0 && studio.at < studio.concepts.count ? studio.concepts[studio.at] : nil
		GeometryReader { box in
		ZStack(alignment: .bottomTrailing) {
			VStack(alignment: .leading, spacing: 6) {
			boards
			Group {
				switch studio.part {
				case "findings": findings
				case "concepts": concepts
				case "spec": ScrollView { spec.background(Thin()) }.scrollIndicators(.visible)
				case "grid":
					if studio.opened > 0 { large } else { grid }
				case "flow":
					if studio.opened > 0 { large } else { Flow(model: model, studio: studio) }
				default:
					Outline(model: model, studio: studio, sight: sight)
						.onDrop(of: [.fileURL, .url, .image], isTargeted: nil) { providers in
							studio.drop(providers)
							return true
						}
				}
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
			.frame(minHeight: studio.opened > 0 ? 260 : nil)
			}
			VStack(alignment: .trailing, spacing: 6) {
			if studio.part == "canvas" {
				Enlarger(sight: sight, model: model, step: { sight.zoom = $0 == 0 ? 1 : min(4, max(0.25, sight.zoom * (1 + $0 * 4))) }, noun: "canvas")
			}
			VStack(spacing: 4) {
				Draft(pulse: model.pulse, hint: studio.part == "spec" ? "Edit the spec above and keep it" : studio.opened > 0 ? "Select or highlight a spot, write the comment here and save it as a task" : shot != nil ? "A note on image \(studio.at + 1), it goes with accept or reject; or a url to add, or a name for a new concept" : pin != nil ? "A comment on finding \(pin?.n ?? 0), it goes with its status" : studio.part == "canvas" ? "A url or .html file to capture a screen, an image url to add, or a name for a new concept" : "A name for a new concept, or a url to add", deep: 0)
				HStack(spacing: 2) {
					if !["spec", "canvas", "flow"].contains(studio.part) {
						Icon(name: "chevron.up", tip: "Previous, ⌥↑") { model.stepDesign(false) }
						Icon(name: "chevron.down", tip: "Next, ⌥↓") { model.stepDesign(true) }
					}
					Spacer(minLength: 6)
					Verdict(accept: false, on: false, tip: "Send the text to the Claude Code session of this project, with the board and what is in focus", symbol: "paperplane") { model.askDesign() }
						.padding(.trailing, 6)
					if studio.opened > 0, ["grid", "flow"].contains(studio.part) {
						Verdict(accept: true, on: false, tip: "Save the comment in the field on the selection, or on the whole screen, as a task", symbol: "pin") { studio.pin() }
					} else if studio.focus > 0, ["flow", "canvas"].contains(studio.part) {
						Verdict(accept: true, on: false, tip: "Save the comment in the field on this screen as a task", symbol: "pin") { studio.pin() }
					} else if studio.part == "spec" {
						Verdict(accept: true, on: false, tip: "Keep the spec; agents read it with slyed design get") { studio.keep() }
					} else if let pin {
						Verdict(accept: false, on: pin.status == "unverified", tip: "Unverified", symbol: "questionmark") { studio.finding(pin.id, "unverified") }
							.padding(.trailing, 6)
						Verdict(accept: false, on: pin.status == "partial", tip: "Partly resolved", symbol: "circle.lefthalf.filled") { studio.finding(pin.id, "partial") }
							.padding(.trailing, 6)
						Verdict(accept: false, on: pin.status == "present", tip: "Still present, ⌥↩") { model.judgeDesign("rejected") }
							.padding(.trailing, 6)
						Verdict(accept: true, on: pin.status == "resolved", tip: "Resolved, ⌘↩") { model.judgeDesign("accepted") }
					} else if let concept {
						Verdict(accept: false, on: false, tip: "Leave \(concept.name) out of the comparison, ⌥↩") { model.judgeDesign("rejected") }
							.padding(.trailing, 6)
						Verdict(accept: true, on: concept.chosen, tip: "Choose \(concept.name), the spec is built from it, ⌘↩") { model.judgeDesign("accepted") }
					} else if let shot {
						let held = studio.current?.takes[shot.id] != nil
						Verdict(accept: false, on: false, tip: "Save the comment in the field on image \(studio.at + 1) as a task", symbol: "pin") { studio.pin() }
							.padding(.trailing, 6)
						Verdict(accept: false, on: false, tip: "Leave image \(studio.at + 1) out of the concept, with the note, ⌥↩") { model.judgeDesign("rejected") }
							.padding(.trailing, 6)
						Verdict(accept: true, on: held, tip: "Pick image \(studio.at + 1) into " + (studio.current?.name ?? "a new concept") + ", with the note, ⌘↩") { model.judgeDesign("accepted") }
					}
				}
			}
			.modifier(Composer(deep: 0))
			.frame(width: min(560, max(380, (box.size.width + (model.bare ? 0 : model.width + 16) + 20) * 0.36)) - 20)
			}
		}
		}
		.onChange(of: model.indexed) { studio.load() }
		.modifier(Screen(model: model))
	}
}
