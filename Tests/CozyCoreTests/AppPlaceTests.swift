import Foundation
import Testing
@testable import CozyCore

@Suite struct AppPlaceTests {
    @Test func anAppRunFromARandomisedPathIsTranslocatedAndCannotBeUpdated() {
        let path = "/private/var/folders/8y/x/T/AppTranslocation/6F0C-11/d/cozydev.app"
        #expect(AppPlace.isTranslocated(path))
        #expect(!AppPlace.updatable(bundlePath: path, volumeIsReadOnly: false))
    }
    @Test func anAppOnAReadOnlyVolumeCannotBeUpdatedAndOneInApplicationsCan() {
        #expect(!AppPlace.updatable(bundlePath: "/Volumes/cozydev/cozydev.app", volumeIsReadOnly: true))
        #expect(AppPlace.updatable(bundlePath: "/Applications/cozydev.app", volumeIsReadOnly: false))
        #expect(!AppPlace.isTranslocated("/Users/x/AppTranslocation notes/cozydev.app"))
    }
}

@Suite struct InApplicationsTests {
    private let home = URL(fileURLWithPath: "/Users/someone")

    @Test func onlyABundleDirectlyInAnApplicationsFolderIsInstalled() {
        #expect(AppPlace.inApplications("/Applications/cozydev.app", home: home))
        #expect(AppPlace.inApplications("/Users/someone/Applications/cozydev.app", home: home))
        #expect(!AppPlace.inApplications("/Volumes/cozydev/cozydev.app", home: home))
        #expect(!AppPlace.inApplications("/Applications/Utilities/cozydev.app", home: home))
        #expect(!AppPlace.inApplications("/Users/someone/Desktop/cozydev.app", home: home))
        #expect(!AppPlace.inApplications("/Users/other/Applications/cozydev.app", home: home))
    }
}
