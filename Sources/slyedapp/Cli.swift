import Foundation

/// The cli the app runs: the one a checkout install names in Info.plist, else the helper a packed Slyed.app carries.
let slyedCli = Bundle.main.object(forInfoDictionaryKey: "SlyedCli") as? String ?? Bundle.main.bundlePath + "/Contents/Helpers/slyed"
