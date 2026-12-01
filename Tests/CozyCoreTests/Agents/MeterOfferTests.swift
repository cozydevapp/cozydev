import Testing
@testable import CozyCore

@Suite struct MeterOfferTests {
    @Test func theMenuAddsRemovesOrReconnects() {
        #expect(MeterOffer.menu(hooks: .missing, answer: .accepted, meter: .ours) == .remove)
        #expect(MeterOffer.menu(hooks: .missing, answer: .accepted, meter: .other) == nil)
        #expect(MeterOffer.menu(hooks: .missing, answer: .none, meter: .none) == nil)
        #expect(MeterOffer.menu(hooks: .installed, answer: .none, meter: .refused("x")) == nil)
        #expect(MeterOffer.menu(hooks: .installed, answer: .none, meter: .none) == .add)
        #expect(MeterOffer.menu(hooks: .installed, answer: .declined, meter: .other) == .add)
        #expect(MeterOffer.menu(hooks: .installed, answer: .accepted, meter: .ours) == .remove)
        #expect(MeterOffer.menu(hooks: .installed, answer: .declined, meter: .ours) == .remove)
        #expect(MeterOffer.menu(hooks: .installed, answer: .accepted, meter: .other) == .reconnect)
        #expect(MeterOffer.menu(hooks: .installed, answer: .accepted, meter: .none) == .reconnect)
    }
}
