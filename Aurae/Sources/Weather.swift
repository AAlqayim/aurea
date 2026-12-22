import SwiftUI

/// Current weather for Today's pick, from open-meteo.com (free, no key). The place starts as the city of the
/// phone's time zone, so no location permission is needed, and can be changed by hand.
@MainActor
@Observable
final class WeatherModel {
    static let shared = WeatherModel()

    struct Reading: Codable { var place: String; var temperature: Double; var humidity: Double; var at: Date }
    private(set) var reading: Reading?
    private(set) var failed = false
    private let key = "aurae.weather.v1"
    private let placeKey = "aurae.weather.place"

    /// Chosen city, else the time zone's ("Asia/Bahrain"). Zones without a city, like "GMT", give none.
    var place: String {
        if let p = UserDefaults.standard.string(forKey: placeKey) { return p }
        let zone = TimeZone.current.identifier
        guard zone.contains("/"), !zone.hasPrefix("Etc/"), let city = zone.split(separator: "/").last else { return "" }
        return city.replacingOccurrences(of: "_", with: " ")
    }

    private init() {
        if let d = UserDefaults.standard.data(forKey: key), let r = try? JSONDecoder().decode(Reading.self, from: d),
           Date().timeIntervalSince(r.at) < 6 * 3600 { reading = r }
    }

    func refresh(force: Bool = false) async {
        guard !place.isEmpty else { return }
        if !force, let r = reading, Date().timeIntervalSince(r.at) < 1800 { return }
        if let r = await Self.fetch(place) { store(r) } else { failed = reading == nil }
    }

    /// Returns false when the place can't be found, leaving the current one unchanged.
    func change(to name: String) async -> Bool {
        guard let r = await Self.fetch(name) else { return false }
        UserDefaults.standard.set(name, forKey: placeKey)
        store(r)
        return true
    }

    private func store(_ r: Reading) {
        withAnimation(.smooth) { reading = r; failed = false }
        if let d = try? JSONEncoder().encode(r) { UserDefaults.standard.set(d, forKey: key) }
    }

    private struct Geo: Decodable { struct R: Decodable { let name: String; let latitude: Double; let longitude: Double }; let results: [R]? }
    private struct Now: Decodable { struct C: Decodable { let temperature_2m: Double; let relative_humidity_2m: Double }; let current: C }

    nonisolated private static func fetch(_ place: String) async -> Reading? {
        var g = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        g.queryItems = [.init(name: "name", value: place), .init(name: "count", value: "1")]
        guard let (gd, _) = try? await URLSession.shared.data(from: g.url!),
              let hit = (try? JSONDecoder().decode(Geo.self, from: gd))?.results?.first else { return nil }
        var w = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        w.queryItems = [.init(name: "latitude", value: "\(hit.latitude)"), .init(name: "longitude", value: "\(hit.longitude)"),
                        .init(name: "current", value: "temperature_2m,relative_humidity_2m")]
        guard let (wd, _) = try? await URLSession.shared.data(from: w.url!),
              let now = try? JSONDecoder().decode(Now.self, from: wd) else { return nil }
        return Reading(place: hit.name, temperature: now.current.temperature_2m, humidity: now.current.relative_humidity_2m, at: .now)
    }
}

/// Small sheet to change the weather city.
struct PlaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Weather for").font(Theme.display(24)).foregroundStyle(Theme.cream)
            TextField("", text: $text, prompt: Text("City").foregroundStyle(Theme.muted))
                .focused($focused).submitLabel(.done).foregroundStyle(Theme.cream)
                .padding(14).background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onSubmit(save)
            if let error { Text(error).font(Theme.label(13)).foregroundStyle(Theme.muted) }
            Button(action: save) {
                Text(busy ? "Checking…" : "Save").font(Theme.label(16, .medium)).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.gold, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .disabled(busy)
            Text("Weather by Open-Meteo.com").font(Theme.label(11)).foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
        }
        .padding(24)
        .background(Theme.ink)
        .onAppear { text = WeatherModel.shared.place; focused = true }
    }
    private func save() {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !busy else { return }
        busy = true
        Task {
            if await WeatherModel.shared.change(to: t) { dismiss() }
            else { error = "Couldn't find weather for \u{201C}\(t)\u{201D}." }
            busy = false
        }
    }
}
