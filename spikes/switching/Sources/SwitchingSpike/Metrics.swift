import Foundation
import Darwin

func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
func elapsed(_ start: UInt64) -> Double {
    let end = now()
    return end >= start ? Double(end - start) / 1_000_000 : 0
}
func footprint() -> UInt64? {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
    let status = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return status == KERN_SUCCESS ? info.phys_footprint : nil
}

struct Sample: Codable {
    let session: UInt64
    var beginCallbackMinusRawEvent: Double?
    var endCallbackMinusRawEvent: Double?
    var callbackIntervalNs: UInt64?
    var windowCount = 0
    var listingMs: Double?
    var panelMs: Double?
    var picturesEnabled = false
    var discoveries = 0
    var discoveryMs: Double?
    var peakOutstandingShots = 0
    var captureRequests = 0
    var freshPictures = 0
    var cacheHits = 0
    var firstPictureMs: Double?
    var selectedPictureMs: Double?
    var firstFiveMs: Double?
    var allPicturesMs: Double?
    var captureErrors = 0
    var cacheBytes = 0
    var focusRequested = false
    var focusVerified = false
    var releaseToVerifiedMs: Double?
    var focusRejected = false
    var canceled = false
    var peakFootprint: UInt64?
    var endFootprint: UInt64?
}

@MainActor final class Metrics {
    struct Run: Codable {
        var axGranted = false
        var screenGranted = false
        var tapInstalled = false
        var tapLocation: UInt32 = 0
        var usesOption = false
        var makeKeyEnabled = true
        var tapTimeouts = 0
        var tapUserDisables = 0
        var idleFootprint: UInt64?
        var idleCheckpoints: [UInt64] = []
        var samples: [Sample] = []
    }
    var run = Run()
    private let url: URL?
    private(set) var writeFailed = false
    init() {
        let bundle = Bundle.main.bundleURL
        let root = (0..<4).reduce(bundle) { path, _ in path.deletingLastPathComponent() }
        let anchored = root.appendingPathComponent("spikes/switching/build/Focuser.app").standardizedFileURL.path == bundle.standardizedFileURL.path
        url = anchored ? root.appendingPathComponent("local/switching/\(UUID().uuidString).json") : nil
    }
    func save() {
        guard let url else { writeFailed = true; return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(run).write(to: url, options: .atomic)
            writeFailed = false
        } catch { writeFailed = true }
    }
}
