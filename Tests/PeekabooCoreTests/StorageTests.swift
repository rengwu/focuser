import Foundation
import Testing
import PeekabooCore

@Test func pictureCacheChargesRowsAndEvictsLeastRecentlyStored() {
    var cache = PictureCache<Int, String>()
    let mib = 1024 * 1024
    #expect(cache.store("one", for: 1, bytesPerRow: 4 * mib, height: 2).isEmpty)
    cache.store("two", for: 2, bytesPerRow: 4 * mib, height: 2)
    #expect(cache.bytes == 16 * mib)
    #expect(cache[1] == "one")
    #expect(cache.store("three", for: 3, bytesPerRow: mib, height: 1) == [1])
    #expect(cache[1] == nil && cache[2] == "two" && cache.bytes == 9 * mib)
    cache.store("new two", for: 2, bytesPerRow: 4 * mib, height: 2)
    #expect(cache.store("four", for: 4, bytesPerRow: 8 * mib, height: 1) == [3])
    #expect(cache[2] == "new two" && cache.bytes == 16 * mib)
    #expect(cache.prune(to: [4]) == [2])
    #expect(cache.bytes == 8 * mib && cache[2] == nil)
    cache.clear()
    #expect(cache.bytes == 0 && cache[4] == nil)
}

@Test func oversizeInvalidAndOverflowingPicturesDoNotSurvive() {
    var cache = PictureCache<Int, Int>()
    cache.store(1, for: 1, bytesPerRow: 32, height: 2)
    #expect(cache.store(2, for: 1, bytesPerRow: Int.max, height: 2) == [1])
    for (stride, height) in [(16 * 1024 * 1024 + 1, 1), (-1, -1), (0, 10)] {
        cache.store(3, for: 2, bytesPerRow: stride, height: height)
        #expect(cache.bytes == 0 && cache[2] == nil)
    }
}

@Test func defaultsAndPersistentRoundTrip() throws {
    let name = "test.peekaboo.core." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: name))
    defer { store.removePersistentDomain(forName: name) }
    var s = Settings(defaults: store)
    #expect(s == Settings())
    #expect(s.shortcut == .commandTab && s.displayScope == .allDisplays)
    #expect(s.showPictures && s.pictureHeight == 128 && s.panelMaterial == .glass)
    #expect(s.panelDelayMilliseconds == 80 && !s.keepPanelOpen && !s.hideMenuBarIcon && s.excludedBundleIDs.isEmpty)
    s.shortcut = .optionTab; s.displayScope = .thisDisplay; s.showPictures = false
    s.pictureHeight = 224; s.panelMaterial = .blurred; s.panelDelayMilliseconds = 0
    s.keepPanelOpen = true; s.hideMenuBarIcon = true; s.excludedBundleIDs = ["fixture.one","fixture.two"]
    s.save(to: store)
    let reopened = try #require(UserDefaults(suiteName: name))
    #expect(Settings(defaults: reopened) == s)
    #expect(Set(store.persistentDomain(forName: name)?.keys.map { $0 } ?? []) == Set(Settings.Key.allCases.map(\.rawValue)))
}

@Test func clampSettingsAndRejectCorruptStoredTypes() throws {
    let name = "test.peekaboo.core." + UUID().uuidString
    let store = try #require(UserDefaults(suiteName: name))
    defer { store.removePersistentDomain(forName: name) }
    for (height, delay, expectedHeight, expectedDelay) in [(-7,999,64,250),(64,0,64,0),(72,120,72,120),(256,250,256,250),(999,-7,256,0)] {
        store.set(height, forKey: "pictureHeight"); store.set(delay, forKey: "panelDelayMilliseconds")
        let s = Settings(defaults: store)
        #expect(s.pictureHeight == expectedHeight && s.panelDelayMilliseconds == expectedDelay)
    }
    store.set(true, forKey: "pictureHeight"); store.set("bad", forKey: "panelDelayMilliseconds")
    store.set("yes", forKey: "keepPanelOpen"); store.set(3, forKey: "showPictures"); store.set("future", forKey: "shortcut")
    #expect(Settings(defaults: store) == Settings())
    var s = Settings(); s.pictureHeight = Int.max; s.panelDelayMilliseconds = Int.min
    #expect(s.pictureHeight == 256 && s.panelDelayMilliseconds == 0)
}

@Test func revealDelayUsesConfiguredValueAndCallbackClock() {
    var keys = KeySession()
    _ = keys.key(.tab, down: true, held: true, shift: false, extra: false)
    #expect(!keys.canReveal(1, began: 50, now: 49, delay: 0))
    #expect(keys.canReveal(1, began: 50, now: 50, delay: 0))
    #expect(!keys.canReveal(1, began: 50, now: 149, delay: 100))
    #expect(keys.canReveal(1, began: 50, now: 150, delay: 100))
}
