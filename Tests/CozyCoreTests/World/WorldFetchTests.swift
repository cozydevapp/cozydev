import Foundation
import Testing

@testable import CozyCore

/// What the stub saw, per URL, since the tests run side by side.
private final class Seen: @unchecked Sendable {
    static let shared = Seen()
    private let lock = NSLock()
    private var requests: [URL: Int] = [:]
    private var sent: [URL: Int] = [:]
    private var stopped: [URL: Int] = [:]  // the pieces sent when stopLoading came
    func request(_ url: URL) { lock.withLock { requests[url, default: 0] += 1 } }
    func piece(_ url: URL) { lock.withLock { sent[url, default: 0] += 1 } }
    func stop(_ url: URL) { lock.withLock { stopped[url] = sent[url, default: 0] } }
    func requestCount(_ url: URL) -> Int { lock.withLock { requests[url, default: 0] } }
    func pieces(_ url: URL) -> Int { lock.withLock { sent[url, default: 0] } }
    func piecesWhenStopped(_ url: URL) -> Int? { lock.withLock { stopped[url] } }
}

/// Answers 200 with `total` bytes in `piece`-sized pieces, no Content-Length, each piece from a queue of its own
/// moment so the client can cancel between them. The URL's query says `total` and `piece`.
private final class StubProtocol: URLProtocol, @unchecked Sendable {
    private let queue = DispatchQueue(label: "stub")
    private var cancelled = false
    private let flag = NSLock()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        Seen.shared.request(url)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        let total = Int(items.first { $0.name == "total" }!.value!)!
        let piece = Int(items.first { $0.name == "piece" }!.value!)!
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [:])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        send(left: total, piece: piece, url: url)
    }
    /// One piece, and the next only 5 ms after it was handed over: under a loaded machine the pieces never queue up
    /// into a burst that outruns the client's cancel.
    private func send(left: Int, piece: Int, url: URL) {
        queue.asyncAfter(deadline: .now() + .milliseconds(5)) { [self] in
            guard !flag.withLock({ cancelled }) else { return }
            guard left > 0 else { client?.urlProtocolDidFinishLoading(self); return }
            let n = min(piece, left)
            Seen.shared.piece(url)
            client?.urlProtocol(self, didLoad: Data(count: n))
            send(left: left - n, piece: piece, url: url)
        }
    }
    override func stopLoading() {
        flag.withLock { cancelled = true }
        Seen.shared.stop(request.url!)
    }
}

private func stubbed() -> URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubProtocol.self]
    return configuration
}

private func url(_ name: String, total: Int, piece: Int) -> URL {
    URL(string: "https://stub.invalid/\(name)?total=\(total)&piece=\(piece)")!
}

private func answer(_ fetch: WorldFetch, _ url: URL) async -> Data? {
    await withCheckedContinuation { continuation in
        fetch.get(url) { continuation.resume(returning: $0) }
    }
}

@Suite struct WorldFetchTests {
    @Test func anAnswerOverTheLimitIsCutAndGivesNothing() async {
        let big = url("over", total: 4 << 20, piece: 64 << 10)
        let result = await answer(WorldFetch(offline: false, configuration: stubbed()), big)
        #expect(result == nil)
        // stopLoading follows the cancel a moment after done.
        for _ in 0..<100 where Seen.shared.piecesWhenStopped(big) == nil { try? await Task.sleep(for: .milliseconds(10)) }
        let stopped = Seen.shared.piecesWhenStopped(big)
        #expect(stopped != nil && stopped! < 64)
    }

    @Test func offlineAsksNothing() async {
        let small = url("offline", total: 10, piece: 10)
        let result = await answer(WorldFetch(offline: true, configuration: stubbed()), small)
        #expect(result == nil)
        #expect(Seen.shared.requestCount(small) == 0)
    }

    @Test func anAnswerAtTheLimitIsTaken() async {
        let edge = url("edge", total: 1000, piece: 300)
        let result = await answer(WorldFetch(offline: false, configuration: stubbed(), limit: 1000), edge)
        #expect(result?.count == 1000)
        let over = url("edgeplus", total: 1001, piece: 300)
        #expect(await answer(WorldFetch(offline: false, configuration: stubbed(), limit: 1000), over) == nil)
    }

    /// Each satellite is asked for when its day is out or it has no elements, and not again until the next: a satellite
    /// fetched an hour ago is not asked, one fetched a day ago and one never fetched are, and once their answers are kept
    /// none is.
    @Test func eachSatelliteIsFetchedOnceADay() async {
        let now = Date(timeIntervalSince1970: 1_792_900_000)
        let elements = OrbitElements(
            epoch: now, meanMotion: 15.5, eccentricity: 0.0005, inclination: 51.6, raOfAscNode: 0, argOfPericenter: 0,
            meanAnomaly: 0, meanMotionDot: 1e-4)
        let stub: @Sendable (Satellite) -> URL = { url("daily-\($0.rawValue)", total: 10, piece: 10) }
        var cache = WorldCache()
        cache.store(elements, for: .iss, at: now.addingTimeInterval(-3600))
        cache.store(elements, for: .hubble, at: now.addingTimeInterval(-WorldFeedParsing.satelliteInterval))
        let answered = Answered()
        let asked = SatelliteFetch.fetchDue(
            cache, at: now, net: WorldFetch(offline: false, configuration: stubbed()), url: stub
        ) { satellite, _ in answered.add(satellite) }
        #expect(Set(asked) == [.hubble, .tiangong])
        for _ in 0..<200 where answered.count < 2 { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(Seen.shared.requestCount(stub(.iss)) == 0)
        #expect(Seen.shared.requestCount(stub(.hubble)) == 1)
        #expect(Seen.shared.requestCount(stub(.tiangong)) == 1)
        // Kept now, none is due again until its own day has passed: the station first, the two others a day from now.
        cache.store(elements, for: .hubble, at: now)
        cache.store(elements, for: .tiangong, at: now)
        #expect(cache.satellitesDue(at: now.addingTimeInterval(3600 - 1)).isEmpty)
        #expect(cache.satellitesDue(at: now.addingTimeInterval(WorldFeedParsing.satelliteInterval - 3600)) == [.iss])
        #expect(Set(cache.satellitesDue(at: now.addingTimeInterval(WorldFeedParsing.satelliteInterval))) == Set(Satellite.allCases))
    }
}

/// The satellites whose answers have come, as the fetch's callbacks give them from any thread.
private final class Answered: @unchecked Sendable {
    private let lock = NSLock()
    private var satellites: [Satellite] = []
    func add(_ satellite: Satellite) { lock.withLock { satellites.append(satellite) } }
    var count: Int { lock.withLock { satellites.count } }
}
