import Testing
import FocuserCore

@Test func captionPairsAppAndWindowWithoutRepeatingTheAppName() {
    #expect(tileCaption(appName: "Helium", windowTitle: "Drafts (13)") == "Helium - Drafts (13)")
    #expect(tileCaption(appName: "Finder", windowTitle: "") == "Finder")
    #expect(tileCaption(appName: "Finder", windowTitle: " \t\n") == "Finder")
    #expect(tileCaption(appName: " Finder ", windowTitle: " fINdEr\n") == "Finder")
    #expect(tileCaption(appName: "", windowTitle: "Downloads") == "Downloads")
    #expect(tileCaption(appName: "", windowTitle: "") == "")
}
