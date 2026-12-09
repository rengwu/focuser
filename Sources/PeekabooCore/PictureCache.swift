/// Values are charged by decoded storage. Looking up a value preserves its eviction order.
public struct PictureCache<Key: Hashable, Image> {
    public static var byteLimit: Int { 16 * 1024 * 1024 }
    public private(set) var bytes = 0
    private var entries: [Key: (image: Image, cost: Int)] = [:]
    private var storedOrder: [Key] = []

    public init() {}
    public subscript(key: Key) -> Image? { entries[key]?.image }

    /// Returns all keys no longer cached, so the panel can release their images too.
    @discardableResult
    public mutating func store(_ image: Image, for key: Key, bytesPerRow: Int, height: Int) -> [Key] {
        let replaced = remove(key)
        let (cost, overflow) = bytesPerRow.multipliedReportingOverflow(by: height)
        guard bytesPerRow > 0, height > 0, !overflow, cost <= Self.byteLimit else { return replaced ? [key] : [] }
        var evicted: [Key] = []
        while bytes > Self.byteLimit - cost, let first = storedOrder.first {
            remove(first)
            evicted.append(first)
        }
        entries[key] = (image, cost)
        storedOrder.append(key)
        bytes += cost
        return evicted
    }

    @discardableResult
    private mutating func remove(_ key: Key) -> Bool {
        guard let old = entries.removeValue(forKey: key) else { return false }
        bytes -= old.cost
        storedOrder.removeAll { $0 == key }
        return true
    }

    @discardableResult
    public mutating func prune(to present: Set<Key>) -> [Key] {
        let removed = storedOrder.filter { !present.contains($0) }
        for key in removed { remove(key) }
        return removed
    }

    public mutating func clear() {
        entries.removeAll()
        storedOrder.removeAll()
        bytes = 0
    }
}
