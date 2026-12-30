import SwiftUI

struct Strip: PreferenceKey {
	struct Held: Equatable {
		let key: Int
		let view: AnyView

		static func == (a: Held, b: Held) -> Bool {
			a.key == b.key
		}
	}

	static let defaultValue: Held? = nil

	static func reduce(value: inout Held?, nextValue: () -> Held?) {
		value = nextValue() ?? value
	}
}
