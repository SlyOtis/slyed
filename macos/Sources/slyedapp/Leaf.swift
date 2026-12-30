import AppKit
import WebKit

final class Leaf: WKWebView {
	let target: URL
	let wide: Double
	var live = false

	init(_ target: URL, _ wide: Double) {
		self.target = target
		self.wide = wide
		super.init(frame: .zero, configuration: WKWebViewConfiguration())
		open()
	}

	required init?(coder: NSCoder) { nil }

	override func hitTest(_ point: NSPoint) -> NSView? { live ? super.hitTest(point) : nil }

	override func layout() {
		super.layout()
		if frame.width > 0 { pageZoom = frame.width / wide }
	}

	func open() {
		if target.isFileURL {
			loadFileURL(target, allowingReadAccessTo: target.deletingLastPathComponent())
		} else {
			load(URLRequest(url: target))
		}
	}

	func settle() {
		if let first = backForwardList.backList.first {
			go(to: first)
		} else {
			evaluateJavaScript("scrollTo(0, 0)")
		}
	}
}
