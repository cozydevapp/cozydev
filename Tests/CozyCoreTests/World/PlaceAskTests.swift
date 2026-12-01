import Testing

@testable import CozyCore

@Test func aFirstLaunchAsksAndALaterOneLocates() {
    #expect(PlaceAsk.step(permission: .notAsked, city: false, hasLocated: false, asks: true) == .ask)
    #expect(PlaceAsk.step(permission: .allowed, city: false, hasLocated: true, asks: true) == .locate)
}

@Test func aPermissionTakenBackForgetsThePlaceItGave() {
    // The spec: after a no, the time zone's city stands.
    #expect(PlaceAsk.step(permission: .denied, city: false, hasLocated: true, asks: true) == .forget)
    #expect(PlaceAsk.step(permission: .denied, city: false, hasLocated: false, asks: true) == .nothing)
}

@Test func aCityInTheWindowNeedsNoLocation() {
    for p in [PlaceAsk.Permission.notAsked, .allowed] {
        #expect(PlaceAsk.step(permission: p, city: true, hasLocated: false, asks: true) == .nothing)
    }
}

@Test func aLaunchThatDoesNotAskLeavesThePlaceAlone() {
    for p in [PlaceAsk.Permission.notAsked, .allowed, .denied] {
        #expect(PlaceAsk.step(permission: p, city: false, hasLocated: true, asks: false) == .nothing)
    }
}

@Test func aPermissionTakenBackForgetsTheLocatedPlaceEvenUnderACity() {
    // Dropping the city afterwards must not bring the place back that the Mac no longer lets cozydev have.
    #expect(PlaceAsk.step(permission: .denied, city: true, hasLocated: true, asks: true) == .forget)
}

@Test func whenInUseIsAllowedAndOnlyRefusalsAreDenied() {
    // macOS: 0 notDetermined, 1 restricted, 2 denied, 3 authorizedAlways, 4 authorizedWhenInUse.
    #expect(PlaceAsk.permission(rawStatus: 0) == .notAsked)
    #expect(PlaceAsk.permission(rawStatus: 3) == .allowed)
    #expect(PlaceAsk.permission(rawStatus: 4) == .allowed)
    #expect(PlaceAsk.permission(rawStatus: 1) == .denied)
    #expect(PlaceAsk.permission(rawStatus: 2) == .denied)
    #expect(PlaceAsk.permission(rawStatus: 99) == .denied)
}
