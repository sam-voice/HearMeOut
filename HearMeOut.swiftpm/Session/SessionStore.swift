//  HearMeOut — practice history
//

import Foundation
import Observation

/// Keeps the last few dozen sessions on disk so the app can show whether the
/// user is actually improving. Everything stays in the app's own container;
/// nothing is sent anywhere.
@MainActor
@Observable
final class SessionStore {
    static let shared = SessionStore()

    /// Newest first.
    private(set) var records: [SessionRecord] = []

    /// Enough to draw a trend without the file growing forever.
    private let limit = 60
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        load()
    }

    func add(_ record: SessionRecord) {
        records.insert(record, at: 0)
        if records.count > limit {
            records.removeLast(records.count - limit)
        }
        save()
    }

    /// Replaces a record already saved — used when the user rates how they
    /// feel after the summary is already on screen.
    func update(_ record: SessionRecord) {
        guard let index = records.firstIndex(where: { $0.id == record.id }) else { return }
        records[index] = record
        save()
    }

    func records(for mode: PracticeMode) -> [SessionRecord] {
        records.filter { $0.mode == mode }
    }

    /// The sessions in this mode before `record`, newest first.
    func previous(before record: SessionRecord) -> [SessionRecord] {
        records(for: record.mode).filter { $0.id != record.id && $0.date < record.date }
    }

    /// How many days in a row the user has practised, counting back from
    /// today or yesterday.
    var streak: Int {
        let calendar = Calendar.current
        let days = Set(records.map { calendar.startOfDay(for: $0.date) }).sorted(by: >)
        guard let newest = days.first else { return 0 }

        let today = calendar.startOfDay(for: .now)
        guard let daysAgo = calendar.dateComponents([.day], from: newest, to: today).day, daysAgo <= 1 else {
            return 0
        }

        var streak = 1
        for (earlier, later) in zip(days.dropFirst(), days) {
            guard calendar.dateComponents([.day], from: earlier, to: later).day == 1 else { break }
            streak += 1
        }
        return streak
    }

    /// The hardest audience the user has unlocked. Exposure only works if it
    /// is graded: jumping straight to the full room is the thing people
    /// avoid, not the thing that helps.
    var unlockedExposureLevel: ExposureLevel {
        get {
            ExposureLevel(rawValue: UserDefaults.standard.integer(forKey: Self.unlockedKey)) ?? .emptyRoom
        }
        set {
            guard newValue.rawValue > unlockedExposureLevel.rawValue else { return }
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.unlockedKey)
        }
    }

    private static let unlockedKey = "unlockedExposureLevel"

    func clear() {
        records = []
        save()
    }

    // MARK: - Persistence

    private static func defaultFileURL() -> URL {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? URL.temporaryDirectory
        return base.appendingPathComponent("practice-sessions.json")
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        records = (try? decoder.decode([SessionRecord].self, from: data)) ?? []
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(records) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
