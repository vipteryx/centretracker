import Foundation
import Observation

@Observable
@MainActor
final class ScheduleService {
    private(set) var poolTimes: PoolTimes?
    private(set) var isLoading = false
    /// The last load's failure; cleared by the next successful load.
    private(set) var error: Error?

    private let venue: Venue

    init(venue: Venue) {
        self.venue = venue
    }

    /// Fetches the latest schedule, keeping the previous one if the fetch fails.
    /// Does nothing if a load is already running.
    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            poolTimes = try await fetch()
            error = nil
        } catch {
            // Leaving the screen cancels the load; that isn't a failure worth showing.
            guard !Task.isCancelled else { return }
            self.error = error
        }
    }

    private func fetch() async throws -> PoolTimes {
        let (data, response) = try await URLSession.shared.data(from: venue.poolTimesURL)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try PoolTimes(json: data)
    }
}
