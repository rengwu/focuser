import AppKit

#if PEEKABOO_TESTING
import PeekabooCore
if Bundle.main.bundleIdentifier == "local.peekaboo.preferences-fixture", !CommandLine.arguments.contains("--selftest-worker") { exit(2) }
if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--settings-renders=") }),
   let id = UUID(uuidString: String(arg.dropFirst("--settings-renders=".count))) {
    do { try renderSettings(id); exit(0) }
    catch { FileHandle.standardError.write(Data("Settings render failed: \(error)\n".utf8)); exit(1) }
}
if CommandLine.arguments.contains("--inventory") {
    guard isatty(STDOUT_FILENO) == 1, AXIsProcessTrusted() else {
        FileHandle.standardError.write(Data("Inventory requires Accessibility and a terminal.\n".utf8)); exit(2)
    }
    let inventory = InventoryReader().read(audit: true, excluded: Settings(defaults: .standard).excludedBundleIDs)
    for row in inventory.auditRows {
        let label = row.label.components(separatedBy: .controlCharacters).joined(separator: " ")
        print("\(row.reason.isEmpty ? "Included" : row.reason)\t\(label)")
    }
    exit(0)
}
if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--front-probe=") }),
   let id = UUID(uuidString: String(arg.dropFirst("--front-probe=".count))) {
    _ = NSApplication.shared
    exit(probeFrontApplications(id))
}
if CommandLine.arguments.contains("--selftest-custodian") { runCustodian(); exit(0) }
if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--selftest=") }),
   let id = UUID(uuidString: String(arg.dropFirst("--selftest=".count))) { exit(runSelfTest(id)) }
#endif
let application = NSApplication.shared
let delegate = Switcher()
#if PEEKABOO_TESTING
if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--measure-idle=") }),
   let id = UUID(uuidString: String(arg.dropFirst("--measure-idle=".count))) {
    delegate.idleTag = Int64.random(in: 1...Int64.max)
    delegate.idleRun = id
}
#endif
application.delegate = delegate
application.run()
