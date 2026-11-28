//
//  SportsEventDetailRefresh.swift
//  Lume
//
//  The refresh loop both game-detail screens (the sheet and the tvOS Match
//  Centre) run while open. `SportsEventDetailLoadMachine` decides whether a
//  tick fetches; this only supplies the clock and the request.
//

import SwiftUI

enum SportsEventDetailRefresh {
    /// Fetches the detail again on the machine's schedule until the calling
    /// view's task is cancelled: every tick while the game is live, once more
    /// at full time. Skips ticks in the background and during playback, like
    /// the score poll. `fixture` is read each tick, so it follows the store.
    static func run(
        _ load: Binding<SportsEventDetailLoadMachine>,
        provider: any SportsDataProvider,
        fixture: () -> SportsFixture
    ) async {
        guard let league = SportsCatalog.league(id: fixture().leagueId) else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(SportsEventDetailLoadMachine.refreshInterval))
            let current = fixture()
            guard !Task.isCancelled, SportsSyncService.shared.allowsLiveWork,
                  let request = load.wrappedValue.refresh(fixtureState: current.status.state) else { continue }
            do {
                let detail = try await provider.eventDetail(league: league, fixture: current)
                guard !Task.isCancelled else { return }
                load.wrappedValue.finish(request, detail: detail)
            } catch {
                guard !Task.isCancelled else { return }
                load.wrappedValue.fail(request)
            }
        }
    }
}
