import Foundation

extension Bundle {
    /// The app's public name. It lives only in the project's display name setting, so it can change in one place.
    var appName: String { object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "the app" }
}

#if os(Linux)
extension URL {
    /// Linux, where the tests run, has no folder for an app's own files.
    static var applicationSupportDirectory: URL { temporaryDirectory }
}
#endif
