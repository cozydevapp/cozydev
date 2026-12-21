import AppKit
import CozyCore

/// The world as the network gives it: the weather and Kp every 15 minutes,
/// the satellites' elements once a day, each kept in `world.json` so the next
/// launch starts with the last of them. A failed fetch keeps what is there.
/// The place is a `city` geocoded once and then stored in `latitude`/`longitude`/`place`, or the located place
/// (`placeSource` "location"), or the city of the Mac's time zone, or Stockholm (`PlaceChoice`). Nothing is fetched while
/// no scene can be seen. `inputs` may be read from any thread.
final class WorldFeed: @unchecked Sendable {
    /// Called on the main thread when something new has come in.
    var onChange: (() -> Void)?

    private let store: SettingsStore
    private var defaults: UserDefaults { store.defaults }
    private let cacheURL: URL
    private let net: WorldFetch
    private let lock = NSLock()
    private var cache = WorldCache()
    private var cityPlace: Place?
    private var locatedPlace: Place?
    private var zonePlace: Place?
    /// The time zone's country, which the City field's search asks first.
    private var zoneCountry: String?
    /// The place changed while nothing was fetched: the next resume fetches whatever the cache holds.
    private var placeChangedWhileHidden = false
    private var weatherTimer: Timer?
    private var satelliteTimer: Timer?
    private var isStarted = false
    private var geocoding = false

    init(store: SettingsStore, cacheURL: URL, net: WorldFetch) {
        self.store = store
        self.cacheURL = cacheURL
        self.net = net
        if let data = try? Data(contentsOf: cacheURL),
            let kept = try? JSONDecoder.world.decode(WorldCache.self, from: data)
        {
            cache = kept
        }
        if let stored = storedPlace() {
            if defaults.string(forKey: "placeSource") == PlaceSource.location.rawValue {
                locatedPlace = stored
            } else {
                cityPlace = stored
            }
        }
        (zonePlace, zoneCountry) = Self.zoneCityAndCountry()
    }

    var inputs: WorldInputs {
        lock.lock()
        defer { lock.unlock() }
        // A given weather is fresh at the scene's pinned moment when one is set, as the remote's is at the scene's
        // day: stamped by the wall clock, a pinned evening more than 6 h after the launch would show no weather. A
        // pinned date run on at a lapse stamps it at the day the scene has reached, so it does not go stale in seconds.
        let now = Date()
        return cache.inputs(place: currentChoice.place).overridden(
            weather: Debug.weatherOverride, kp: Debug.kpOverride,
            freshAt: Debug.pin.moment(now: now, calendar: .current, since: Debug.pinMade) ?? now)
    }

    /// The place the sun, the sky and the weather are seen from now, and where it came from.
    var choice: PlaceChoice { lock.withLock { currentChoice } }

    /// Under the lock.
    private var currentChoice: PlaceChoice {
        PlaceChoice.choose(city: cityPlace, located: locatedPlace, zone: zonePlace)
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged), name: NSApplication.didChangeOcclusionStateNotification,
            object: nil)
        if isSeen() { resume() }
    }

    /// Whether a scene can be seen, which the fetches follow: the app delegate sets it to the engine's
    /// `anySceneSeen`, so a scene outside the terminal keeps the world coming with no terminal window. Until then,
    /// whether any of the app's windows is visible.
    var isSeen: () -> Bool = { NSApp.occlusionState.contains(.visible) }

    /// A scene was seen or hidden: the fetches resume or pause to match.
    func seenMayHaveChanged() {
        guard isStarted else { return }
        isSeen() ? resume() : pause()
    }

    @objc private func occlusionChanged() {
        seenMayHaveChanged()
    }

    private func pause() {
        weatherTimer?.invalidate()
        satelliteTimer?.invalidate()
        weatherTimer = nil
        satelliteTimer = nil
    }

    /// Fetches what is due, now, and starts the timers.
    private func resume() {
        guard weatherTimer == nil, !Debug.worldOffline else { return }
        // The weather and Kp are fetched together, so one moment tells
        // whether both are due.
        let weatherAt = lock.withLock { cache.weatherAt }
        let moved = lock.withLock { () -> Bool in defer { placeChangedWhileHidden = false }; return placeChangedWhileHidden }
        if moved || weatherAt.map({ Date().timeIntervalSince($0) >= WorldFeedParsing.weatherInterval }) ?? true {
            refreshPlaceThenWeather()
        }
        fetchSatellitesIfDue()
        weatherTimer = repeating(WorldFeedParsing.weatherInterval) { [weak self] in self?.refreshPlaceThenWeather() }
        satelliteTimer = repeating(3600) { [weak self] in self?.fetchSatellitesIfDue() }
    }

    private func repeating(_ interval: TimeInterval, _ block: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in block() }
        timer.tolerance = interval * 0.1
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    // MARK: Place

    private func storedPlace() -> Place? {
        // A number, or text that is one (a plain `defaults write`); a run with its own state shadows a dropped place
        // with empty strings (`SettingsStore.set`), which are none.
        func coordinate(_ key: String) -> Bool {
            switch defaults.object(forKey: key) {
            case is NSNumber: return true
            case let text as String: return Double(text.trimmingCharacters(in: .whitespaces)) != nil
            default: return false
            }
        }
        guard coordinate("latitude"), coordinate("longitude") else { return nil }
        return Place(
            name: defaults.string(forKey: "place") ?? "",
            latitude: defaults.double(forKey: "latitude"), longitude: defaults.double(forKey: "longitude"))
    }

    /// The city of the Mac's time zone, from the system's table: read here, never stored.
    private static func zoneCityAndCountry() -> (Place?, String?) {
        guard let table = try? String(contentsOfFile: ZoneTable.path, encoding: .utf8) else { return (nil, nil) }
        let zone = TimeZone.autoupdatingCurrent.identifier
        return (ZoneTable.place(of: zone, in: table), ZoneTable.country(of: zone, in: table))
    }

    /// The system's time zone changed: the zone's city follows it while it is the place in use.
    func timeZoneChanged() {
        let changed = lock.withLock { () -> Bool in
            let before = currentChoice
            (zonePlace, zoneCountry) = Self.zoneCityAndCountry()
            return currentChoice != before
        }
        if changed { placeChanged() }
    }

    /// The located place, kept to about ten kilometres. A city set in the window still wins, so the keys keep
    /// the city's; the located place is held and takes over when the city goes.
    func located(_ place: Place) {
        let coarse = place.coarse
        let keepsKeys = lock.withLock { () -> Bool in
            locatedPlace = coarse
            return cityPlace != nil
        }
        if !keepsKeys { storePlace(coarse, source: .location) }
        placeChanged()
    }

    /// A city is set in the window, which wins over a located place; so do coordinates stored by hand with no
    /// source, which are read as a city's.
    var hasCity: Bool {
        !(defaults.string(forKey: "city") ?? "").isEmpty || lock.withLock { cityPlace != nil }
    }

    /// A located place is held, whether or not a city covers it now.
    var hasLocated: Bool { lock.withLock { locatedPlace != nil } }

    func forgetLocated() {
        lock.withLock { locatedPlace = nil }
        if defaults.string(forKey: "placeSource") == PlaceSource.location.rawValue { clearStoredPlace() }
        placeChanged()
    }

    /// Geocodes the city as before; with nil or empty, drops back to the located place or the zone's.
    func setCity(_ name: String?) {
        let city = name?.trimmingCharacters(in: .whitespaces) ?? ""
        lock.withLock { cityPlace = nil }
        if defaults.string(forKey: "placeSource") != PlaceSource.location.rawValue { clearStoredPlace() }
        store.set(city.isEmpty ? nil : city, for: "city")
        if city.isEmpty {
            if let located = lock.withLock({ locatedPlace }) { storePlace(located, source: .location) }
            placeChanged()
        } else {
            // The scene leaves the old city at once; the new one follows when it is found.
            onChange?()
            refreshPlaceThenWeather()
        }
    }

    /// A city picked from the field's list: its place is known, so nothing is geocoded.
    func setCity(_ chosen: Place) {
        lock.withLock { cityPlace = chosen }
        store.set(chosen.name, for: "city")
        storePlace(chosen, source: .city)
        placeChanged()
    }

    /// The cities that start with what is typed, nearest the place that is not a city first (the located place, or
    /// the time zone's), on the main thread; none for fewer than three letters, offline or when the search fails.
    func suggestCities(_ typed: String, done: @escaping ([CitySuggestion]) -> Void) {
        let (here, country) = lock.withLock {
            (PlaceChoice.choose(city: nil, located: locatedPlace, zone: zonePlace).place, zoneCountry)
        }
        let urls = CitySuggestions.urls(for: typed, country: country)
        guard !Debug.worldOffline, !urls.isEmpty else { return done([]) }
        // Both searches, the country's first; the list is made once both have answered, on the main thread.
        var answers = [[CitySuggestion]](repeating: [], count: urls.count)
        var left = urls.count
        for (index, url) in urls.enumerated() {
            fetch(url, parse: WorldFeedParsing.suggestions(from:)) { found in
                answers[index] = found ?? []
                left -= 1
                if left == 0 { done(CitySuggestions.ranked(answers.flatMap { $0 }, near: here)) }
            }
        }
    }

    /// Every change of the place in use fetches the weather at once: the cache does not know which place its
    /// weather is for.
    private func placeChanged() {
        onChange?()
        if isStarted, isSeen() {
            fetchWeatherAndKp()
        } else {
            lock.withLock { placeChangedWhileHidden = true }
        }
    }

    private func storePlace(_ place: Place, source: PlaceSource) {
        store.set(place.latitude, for: "latitude")
        store.set(place.longitude, for: "longitude")
        store.set(place.name, for: "place")
        store.set(source.rawValue, for: "placeSource")
    }

    private func clearStoredPlace() {
        for key in ["latitude", "longitude", "place", "placeSource"] { store.set(nil, for: key) }
    }

    /// A configured city that has not been found yet is geocoded first.
    private func refreshPlaceThenWeather() {
        let missing = lock.withLock { self.cityPlace == nil }
        if missing, let city = defaults.string(forKey: "city"), !city.isEmpty, !geocoding {
            geocoding = true
            fetch(WorldFeedParsing.geocodeURL(city: city), parse: WorldFeedParsing.place(from:)) { [weak self] found in
                guard let self else { return }
                geocoding = false
                // The city was changed or dropped while the answer was on its way: this answer is not its.
                if defaults.string(forKey: "city") != city {
                    refreshPlaceThenWeather()
                    return
                }
                // A place was picked from the field's list meanwhile, perhaps a namesake: it stands.
                if lock.withLock({ self.cityPlace != nil }) {
                    fetchWeatherAndKp()
                    return
                }
                if let found {
                    storePlace(found, source: .city)
                    lock.withLock { self.cityPlace = found }
                    onChange?()
                }
                fetchWeatherAndKp()
            }
        } else {
            fetchWeatherAndKp()
        }
    }

    // MARK: Fetching

    private func fetchWeatherAndKp() {
        guard !Debug.worldOffline else { return }
        let place = lock.withLock { currentChoice.place }
        fetch(WorldFeedParsing.weatherURL(place), parse: WorldFeedParsing.weather(from:)) { [weak self] weather in
            guard let self, let weather else { return }
            update { $0.store(weather: weather, at: Date()) }
        }
        fetch(WorldFeedParsing.kpURL, parse: WorldFeedParsing.kp(from:)) { [weak self] kp in
            guard let self, let kp else { return }
            update { $0.kp = kp }
        }
    }

    /// Asks for each satellite whose elements are a day old or missing; an answer is kept when it is the satellite's and
    /// an orbit can have it.
    private func fetchSatellitesIfDue() {
        guard !Debug.worldOffline else { return }
        let kept = lock.withLock { cache }
        SatelliteFetch.fetchDue(kept, at: Date(), net: net) { [weak self] satellite, elements in
            guard let elements else { return }
            DispatchQueue.main.async {
                self?.update { $0.store(elements, for: satellite, at: Date()) }
            }
        }
    }

    /// The answer is read, at most `WorldFetch.longestAnswer` bytes of it, and parsed off the main thread; `done`
    /// comes on the main thread with what `parse` made of it, or nil when the request failed, the answer was not a
    /// 200, was too long or was not what `parse` wants.
    private func fetch<T>(_ url: URL, parse: @escaping @Sendable (Data) -> T?, done: @escaping (T?) -> Void) {
        nonisolated(unsafe) let done = done
        net.get(url) { data in
            let parsed = data.flatMap(parse)
            nonisolated(unsafe) let result = parsed
            DispatchQueue.main.async { done(result) }
        }
    }

    private func update(_ change: (inout WorldCache) -> Void) {
        lock.lock()
        change(&cache)
        let snapshot = cache
        lock.unlock()
        try? FileManager.default.createDirectory(
            at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder.world.encode(snapshot) { try? data.write(to: cacheURL, options: .atomic) }
        onChange?()
    }
}

extension JSONEncoder {
    fileprivate static var world: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }
}

extension JSONDecoder {
    fileprivate static var world: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }
}
