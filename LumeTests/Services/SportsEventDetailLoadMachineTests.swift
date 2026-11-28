@testable import Lume
import Testing

struct SportsEventDetailLoadMachineTests {
    private static let detail = SportsEventDetail(commentary: [])
    private static let newer = SportsEventDetail(commentary: [SportsCommentaryEntry(sequence: 1, minute: "90'", text: "Full time.", kind: nil)])

    @Test func `recreated event detail rejects old completion and failure`() {
        var machine = SportsEventDetailLoadMachine()
        let stale = machine.begin(fixtureState: .inProgress)
        machine = SportsEventDetailLoadMachine()
        let current = machine.begin(fixtureState: .inProgress)
        #expect(stale != current)
        let acceptedStaleFinish = machine.finish(stale, detail: nil)
        #expect(!acceptedStaleFinish)
        let acceptedStaleFailure = machine.fail(stale)
        #expect(!acceptedStaleFailure)
        #expect(machine.isLoading)
        let acceptedFailure = machine.fail(current)
        #expect(acceptedFailure)
        let acceptedLateFinish = machine.finish(current, detail: nil)
        #expect(!acceptedLateFinish)
    }

    @Test func `a stale result cannot settle the replacement fixture request`() {
        var machine = SportsEventDetailLoadMachine()
        let stale = machine.begin(fixtureState: .final)
        let current = machine.begin(fixtureState: .final)

        let acceptedStaleResult = machine.finish(stale, detail: nil)
        #expect(!acceptedStaleResult)
        #expect(machine.isLoading)

        let acceptedCurrentResult = machine.finish(current, detail: nil)
        #expect(acceptedCurrentResult)
        #expect(!machine.isLoading)
        #expect(machine.isSettled)
        #expect(machine.detail == nil)
    }

    @Test func `a failure is terminal and a new request resets it`() {
        var machine = SportsEventDetailLoadMachine()
        let failed = machine.begin(fixtureState: .final)

        let acceptedFailure = machine.fail(failed)
        #expect(acceptedFailure)
        #expect(machine.isSettled)
        #expect(!machine.isLoading)
        #expect(!machine.needsRefresh(fixtureState: .final))

        _ = machine.begin(fixtureState: .final)
        #expect(machine.isLoading)
        #expect(!machine.isSettled)
    }

    @Test func `a live game refreshes in place on every tick`() throws {
        var machine = SportsEventDetailLoadMachine()
        machine.finish(machine.begin(fixtureState: .inProgress), detail: Self.detail)

        #expect(machine.needsRefresh(fixtureState: .inProgress))
        let refreshRequest = machine.refresh(fixtureState: .inProgress)
        let refresh = try #require(refreshRequest)
        // The previous answer stays on screen, with no skeleton.
        #expect(machine.detail == Self.detail)
        #expect(!machine.isLoading)
        #expect(machine.isSettled)
        // A request in flight is not doubled.
        let doubled = machine.refresh(fixtureState: .inProgress)
        #expect(doubled == nil)

        let accepted = machine.finish(refresh, detail: Self.newer)
        #expect(accepted)
        #expect(machine.detail == Self.newer)
        #expect(machine.needsRefresh(fixtureState: .inProgress))
    }

    @Test func `a finished game is fetched once more then left alone`() throws {
        var machine = SportsEventDetailLoadMachine()
        machine.finish(machine.begin(fixtureState: .inProgress), detail: Self.detail)

        let fullTimeRequest = machine.refresh(fixtureState: .final)
        let fullTime = try #require(fullTimeRequest)
        machine.finish(fullTime, detail: Self.newer)

        #expect(machine.detail == Self.newer)
        #expect(!machine.needsRefresh(fixtureState: .final))
        let doubled = machine.refresh(fixtureState: .final)
        #expect(doubled == nil)
    }

    @Test func `a game opened before kickoff starts refreshing when it goes live`() {
        var machine = SportsEventDetailLoadMachine()
        machine.finish(machine.begin(fixtureState: .scheduled), detail: nil)

        #expect(!machine.needsRefresh(fixtureState: .scheduled))
        #expect(!machine.needsRefresh(fixtureState: .postponed))
        #expect(machine.needsRefresh(fixtureState: .inProgress))
    }

    @Test func `a failed or empty refresh keeps the previous answer and retries`() throws {
        var machine = SportsEventDetailLoadMachine()
        machine.finish(machine.begin(fixtureState: .inProgress), detail: Self.detail)

        let failedRequest = machine.refresh(fixtureState: .final)
        let failed = try #require(failedRequest)
        let acceptedFailure = machine.fail(failed)
        #expect(acceptedFailure)
        #expect(machine.detail == Self.detail)
        // Still the live answer, so the full-time fetch is tried again.
        #expect(machine.needsRefresh(fixtureState: .final))

        let emptyRequest = machine.refresh(fixtureState: .final)
        let empty = try #require(emptyRequest)
        machine.finish(empty, detail: nil)
        #expect(machine.detail == Self.detail)
        #expect(machine.needsRefresh(fixtureState: .final))
    }

    @Test func `a new fixture load makes an in-flight refresh inert`() throws {
        var machine = SportsEventDetailLoadMachine()
        machine.finish(machine.begin(fixtureState: .inProgress), detail: Self.detail)
        let refreshRequest = machine.refresh(fixtureState: .inProgress)
        let refresh = try #require(refreshRequest)

        _ = machine.begin(fixtureState: .inProgress)
        let accepted = machine.finish(refresh, detail: Self.newer)
        #expect(!accepted)
        #expect(machine.isLoading)
        #expect(machine.detail == nil)
    }
}
