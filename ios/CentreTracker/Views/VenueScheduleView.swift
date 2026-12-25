import SwiftUI

struct VenueScheduleView: View {
    let venue: Venue
    /// Shared with the list, so a schedule it already loaded shows straight away.
    let service: ScheduleService
    @State private var now: Date = .now

    var body: some View {
        Group {
            if let poolTimes = service.poolTimes {
                scheduleList(poolTimes)
            } else if let error = service.error, !service.isLoading {
                ContentUnavailableView(
                    "Unable to Load",
                    systemImage: "wifi.slash",
                    description: Text(error.localizedDescription)
                )
            } else {
                ProgressView("Loading schedule…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(venue.displayName)
        .navigationBarTitleDisplayMode(.large)
        .task { await service.load() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                now = .now
            }
        }
    }

    private func scheduleList(_ poolTimes: PoolTimes) -> some View {
        List {
            AddressSection(venue: venue)
            TodaySection(day: poolTimes.today(for: now), nowMinutes: minutesSinceMidnight(now))
            ForEach(poolTimes.otherDays(for: now)) { day in
                DaySection(day: day)
            }

            // Last updated, as a list footer so it never overlaps rows
            Section {
            } footer: {
                Text("Updated \(poolTimes.lastUpdated.formatted(.relative(presentation: .named)))")
                    .frame(maxWidth: .infinity)
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await service.load() }
    }
}

// MARK: - Address and directions

private struct AddressSection: View {
    let venue: Venue

    var body: some View {
        Section {
            HStack {
                Text(venue.address)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    if let url = venue.appleMapsURL {
                        Link(destination: url) { Label("Apple Maps", systemImage: "map") }
                    }
                    if let url = venue.googleMapsURL {
                        Link(destination: url) { Label("Google Maps", systemImage: "globe") }
                    }
                } label: {
                    Label("Directions", systemImage: "arrow.triangle.turn.up.right.circle")
                        .font(.subheadline.weight(.medium))
                }
            }
        }
    }
}

// MARK: - Day sections

private struct TodaySection: View {
    /// Nil when today isn't in the scraped week.
    let day: Day?
    let nowMinutes: Int

    var body: some View {
        Section {
            if let day {
                if day.listedSessions.isEmpty {
                    PlaceholderRow(text: "No sessions today")
                } else {
                    ForEach(day.listedSessions) { session in
                        SessionRowView(session: session, isActive: session.isActive(at: nowMinutes))
                    }
                }
            } else {
                PlaceholderRow(text: "Schedule not available — pull to refresh")
            }
        } header: {
            Text(day.map { "Today · \($0.dayOfWeek), \($0.shortDateLabel)" } ?? "Today")
                .foregroundStyle(.tint)
                .fontWeight(.semibold)
                .textCase(nil)
        }
    }
}

private struct DaySection: View {
    let day: Day

    var body: some View {
        Section {
            if day.listedSessions.isEmpty {
                PlaceholderRow(text: "Closed")
            } else {
                ForEach(day.listedSessions) { session in
                    SessionRowView(session: session)
                }
            }
        } header: {
            Text("\(day.dayOfWeek), \(day.shortDateLabel)")
                .textCase(nil)
        }
    }
}

private struct PlaceholderRow: View {
    let text: String

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .italic()
    }
}

#Preview {
    NavigationStack {
        VenueScheduleView(venue: .hillcrest, service: ScheduleService(venue: .hillcrest))
    }
}
