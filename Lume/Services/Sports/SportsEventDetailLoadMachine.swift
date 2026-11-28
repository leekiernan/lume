//
//  SportsEventDetailLoadMachine.swift
//  Lume
//
//  Terminal-state and stale-result ownership for the extra event data a game
//  detail screen requests after its fixture header is already available, and
//  the rule for when an open screen fetches it again.
//

import Foundation

/// Owns one fixture-keyed event-detail request. The game sheets retain their
/// own channel resolution and standings cache because those have independent
/// lifecycles; this machine represents only timeline, statistics and lineups.
///
/// A settled load remembers the fixture state it was fetched under. While the
/// game is live the screen asks again every `refreshInterval`; once the game
/// is final it asks one last time for the full-time detail, then stops. A
/// refresh keeps the previous answer on screen, and a refresh that fails or
/// comes back empty leaves it there to be tried again on the next tick.
nonisolated struct SportsEventDetailLoadMachine: Equatable {
    /// How often an open detail screen re-fetches a live game's commentary,
    /// statistics and lineups. ESPN's summary is cacheable for one second, so
    /// this, not any cache, bounds how old the screen can be.
    static let refreshInterval: TimeInterval = 30

    struct Request: Equatable {
        fileprivate let token = RequestToken()
        /// The fixture state the request was made under.
        fileprivate let fixtureState: SportsFixtureState
    }

    private enum Outcome: Equatable {
        case content(SportsEventDetail)
        case unavailable
        case failed
    }

    private struct Settled: Equatable {
        let outcome: Outcome
        /// The fixture state the outcome was fetched under: a live answer is
        /// refreshed, a final one is not.
        let fixtureState: SportsFixtureState
    }

    private enum State: Equatable {
        case idle
        /// The first request: nothing to show yet.
        case loading(Request)
        case settled(Settled)
        /// A newer copy is on its way; the previous one stays on screen.
        case refreshing(Settled, Request)
    }

    private var state: State = .idle

    var detail: SportsEventDetail? {
        let settled: Settled
        switch state {
        case .idle, .loading: return nil
        case let .settled(current), let .refreshing(current, _): settled = current
        }
        guard case let .content(detail) = settled.outcome else { return nil }
        return detail
    }

    /// Only the first request shows a skeleton; a refresh never does.
    var isLoading: Bool {
        if case .loading = state { return true }
        return false
    }

    var isSettled: Bool {
        switch state {
        case .settled, .refreshing: true
        case .idle, .loading: false
        }
    }

    /// Clears a previous fixture's terminal state and grants ownership to its
    /// new request. Its identity makes a provider result from the old sheet
    /// inert if it survives task cancellation.
    mutating func begin(fixtureState: SportsFixtureState) -> Request {
        let request = Request(fixtureState: fixtureState)
        state = .loading(request)
        return request
    }

    /// Whether the screen should fetch again with the fixture now in
    /// `fixtureState`: on every tick while the game is live, and once more
    /// after it ends for the full-time numbers. A scheduled or postponed game
    /// waits for kickoff, and a request already in flight is not doubled.
    func needsRefresh(fixtureState: SportsFixtureState) -> Bool {
        guard case let .settled(settled) = state else { return false }
        switch fixtureState {
        case .inProgress:
            return true
        case .final:
            return settled.fixtureState != .final
        case .scheduled, .postponed:
            return false
        }
    }

    /// Starts a refresh when `needsRefresh` allows one.
    mutating func refresh(fixtureState: SportsFixtureState) -> Request? {
        guard needsRefresh(fixtureState: fixtureState), case let .settled(settled) = state else { return nil }
        let request = Request(fixtureState: fixtureState)
        state = .refreshing(settled, request)
        return request
    }

    /// Applies a result only if it still belongs to the active fixture load.
    /// An empty refresh keeps what is on screen: ESPN answers nothing for an
    /// outage too, and a live game's detail does not disappear mid-match.
    @discardableResult
    mutating func finish(_ request: Request, detail: SportsEventDetail?) -> Bool {
        switch state {
        case .loading(request):
            state = .settled(Settled(outcome: detail.map(Outcome.content) ?? .unavailable, fixtureState: request.fixtureState))
        case let .refreshing(previous, active) where active == request:
            state = .settled(detail.map { Settled(outcome: .content($0), fixtureState: request.fixtureState) } ?? previous)
        default:
            return false
        }
        return true
    }

    /// A transport or decoding failure is terminal for a first load. A failed
    /// refresh keeps the previous answer and its fixture state, so the next
    /// tick tries again. A later fixture gets a new request rather than
    /// inheriting this failure.
    @discardableResult
    mutating func fail(_ request: Request) -> Bool {
        switch state {
        case .loading(request):
            state = .settled(Settled(outcome: .failed, fixtureState: request.fixtureState))
        case let .refreshing(previous, active) where active == request:
            state = .settled(previous)
        default:
            return false
        }
        return true
    }
}
