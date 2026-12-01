import Foundation
import Testing

@testable import CozyCore

private let table = """
    # comment
    AR\t-3436-05827\tAmerica/Argentina/Buenos_Aires\tBuenos Aires (BA, CF)
    IN\t+2232+08822\tAsia/Kolkata
    SE\t+5920+01803\tEurope/Stockholm
    US\t+340308-1181434\tAmerica/Los_Angeles\tPacific
    XX\tnonsense\tNowhere/Odd
    """

@Test func aZonesCityIsReadFromTheSystemsTable() throws {
    let stockholm = try #require(ZoneTable.place(of: "Europe/Stockholm", in: table))
    #expect(stockholm.name == "Stockholm" && abs(stockholm.latitude - 59.333) < 0.01 && abs(stockholm.longitude - 18.05) < 0.01)
    // Degrees, minutes and seconds, a western longitude, and a name of three parts.
    let la = try #require(ZoneTable.place(of: "America/Los_Angeles", in: table))
    #expect(la.name == "Los Angeles" && abs(la.latitude - 34.052) < 0.01 && abs(la.longitude + 118.243) < 0.01)
    let ba = try #require(ZoneTable.place(of: "America/Argentina/Buenos_Aires", in: table))
    #expect(ba.name == "Buenos Aires" && abs(ba.latitude + 34.6) < 0.01 && abs(ba.longitude + 58.45) < 0.01)
}

@Test func aZoneMacOSNamesTheOldWayIsFoundUnderItsNewName() throws {
    // Review Focus 3: all of India would else be in Stockholm.
    let india = try #require(ZoneTable.place(of: "Asia/Calcutta", in: table))
    #expect(abs(india.latitude - 22.533) < 0.01 && abs(india.longitude - 88.367) < 0.01)
}

@Test func aZonesCountryIsReadFromTheTableUnderItsNewNameToo() {
    // The City field asks the country's own towns first.
    #expect(ZoneTable.country(of: "Europe/Stockholm", in: table) == "SE")
    #expect(ZoneTable.country(of: "Asia/Calcutta", in: table) == "IN")
    #expect(ZoneTable.country(of: "Etc/UTC", in: table) == nil)
}

@Test func aZoneTheTableDoesNotHoldIsNoPlace() {
    for zone in ["Etc/UTC", "Nowhere/Odd", "Europe/Stock", ""] { #expect(ZoneTable.place(of: zone, in: table) == nil, "\(zone)") }
    #expect(ZoneTable.place(of: "Europe/Stockholm", in: "") == nil)
    #expect(ZoneTable.place(of: "Europe/Stockholm", in: "SE\t+5920") == nil)
    // A wrong digit count, and a stray character after the longitude.
    #expect(ZoneTable.place(of: "Europe/Stockholm", in: "SE\t+5920+0180\tEurope/Stockholm") == nil)
    #expect(ZoneTable.place(of: "Europe/Stockholm", in: "SE\t+5920+01803x\tEurope/Stockholm") == nil)
}

@Test func everyZoneThisMacKnowsHasAPlaceOrIsNoCity() throws {
    // The table and the aliases together, against the real system: only zones with no city of their own are left.
    let real = try String(contentsOfFile: ZoneTable.path, encoding: .utf8)
    let missing = TimeZone.knownTimeZoneIdentifiers.filter { ZoneTable.place(of: $0, in: real) == nil }
    #expect(missing.allSatisfy { $0 == "GMT" || $0.hasPrefix("Etc/") }, "\(missing)")
}
