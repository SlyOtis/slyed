struct Tagging: Equatable {
	enum Kind {
		case screen, group, flow
	}

	let kind: Kind
	let id: Int
	var listed = false
}
