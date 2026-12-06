import Foundation

public func tileCaption(appName: String, windowTitle: String, showAppName: Bool = true) -> String {
    let app = appName.trimmingCharacters(in: .whitespacesAndNewlines)
    let title = windowTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    if app.isEmpty { return title }
    if title.isEmpty || title.caseInsensitiveCompare(app) == .orderedSame { return app }
    return showAppName ? "\(app) - \(title)" : title
}
