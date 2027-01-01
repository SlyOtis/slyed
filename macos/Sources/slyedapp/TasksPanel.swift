import AppKit
import Combine
import SwiftUI

// The tasks of the project in work, slid in from the right like the questions panel: every task not done, by lane.
struct TasksPanel: View {
	@ObservedObject var model: Model
	let window: CGSize
	private let ticks = Timer.publish(every: 5, on: .main, in: .common).autoconnect()
	static var loading = false

	var root: String {
		TasksPanel.root(model)
	}

	static func root(_ model: Model) -> String {
		model.studio.root.isEmpty ? model.repo : model.studio.root
	}

	static func load(_ model: Model) {
		guard !loading else { return }
		loading = true
		let roots = [root(model), model.repo].filter { !$0.isEmpty }
		DispatchQueue.global(qos: .userInitiated).async {
			let cards = roots.lazy.map { Card.rows($0) }.first { !$0.isEmpty } ?? []
			let open = cards.filter { $0.status != "done" }.sorted { ($0.priority, $0.updated) > ($1.priority, $1.updated) }
			DispatchQueue.main.async {
				loading = false
				if model.ongoing != open { model.ongoing = open }
			}
		}
	}

	func show(_ card: Card) {
		model.tasksOpen = false
		model.needle = "#" + card.number
		if !model.boardOpen { model.board() }
	}

	func row(_ card: Card) -> some View {
		HStack(alignment: .top, spacing: 8) {
			Circle().fill(Board.tone(card.status)).frame(width: 7, height: 7).padding(.top, 5)
			VStack(alignment: .leading, spacing: 3) {
				HStack(spacing: 6) {
					Text("#" + card.number).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Ink.dim)
					Text(card.title).font(.system(size: 12)).foregroundStyle(Ink.fg).lineLimit(2).fixedSize(horizontal: false, vertical: true)
				}
				HStack(spacing: 6) {
					Text(card.status).font(.system(size: 10, weight: .medium)).foregroundStyle(Board.tone(card.status))
					if !card.domain.isEmpty {
						Text(card.domain).font(.system(size: 10)).foregroundStyle(Ink.dim)
					}
					if card.questions > 0 {
						Label("\(card.questions)", systemImage: "questionmark.bubble").font(.system(size: 10)).foregroundStyle(Board.asked)
					}
					Spacer(minLength: 4)
					Text(Board.age(card.updated)).font(.system(size: 10)).monospacedDigit().foregroundStyle(Ink.dim)
				}
			}
		}
		.padding(.horizontal, 8).padding(.vertical, 6)
		.background(RoundedRectangle(cornerRadius: Ink.row).fill(Ink.lift.opacity(0.5)))
		.contentShape(Rectangle()).cursor(.pointingHand)
		.onTapGesture { show(card) }
		.tip("Open #\(card.number) on the board")
	}

	var body: some View {
		let lanes = Dictionary(grouping: model.ongoing) { Board.lane($0.status) }
		VStack(spacing: 0) {
			PanelHead(icon: "checklist", title: "Tasks", detail: (root as NSString).lastPathComponent) {
				Icon(name: "rectangle.split.3x1", tip: "Open the board") {
					model.tasksOpen = false
					if !model.boardOpen { model.board() }
				}
			}
			ScrollView {
				VStack(alignment: .leading, spacing: 10) {
					if model.ongoing.isEmpty {
						Text("No task in work in this project").font(.system(size: 12)).foregroundStyle(Ink.dim)
							.frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 24)
					}
					ForEach(Board.order.filter { $0 != "done" && lanes[$0] != nil }, id: \.self) { lane in
						VStack(alignment: .leading, spacing: 4) {
							HStack(spacing: 6) {
								PanelHead<EmptyView>.caps(lane)
								Text("\(lanes[lane]?.count ?? 0)").font(.system(size: 10)).monospacedDigit().foregroundStyle(Ink.dim)
							}
							ForEach(lanes[lane] ?? []) { row($0) }
						}
					}
				}
				.padding(12)
			}
			.frame(height: max(window.height - 130, 380))
		}
		.modifier(Dialog(model: model, window: window, share: 0.32, least: 340, most: 480))
		.onAppear { TasksPanel.load(model) }
		.onReceive(ticks) { _ in TasksPanel.load(model) }
	}
}

// The title bar button that slides the tasks panel in, with the count of tasks in work.
struct TasksButton: View {
	@ObservedObject var model: Model

	var body: some View {
		Icon(name: "checklist", on: model.tasksOpen, tip: "Tasks: every task in work in this project, slid in on the right") { model.tasksOpen.toggle() }
			.overlay(alignment: .topTrailing) { Tally(count: model.ongoing.count) }
			.onAppear { TasksPanel.load(model) }
	}
}
