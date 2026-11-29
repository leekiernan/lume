//
//  TVStreamInfoIntro.swift
//  Lume
//
//  Where the tvOS player shows the Advanced stream-info chips
//  (`StreamInfoChipRow`). They belong in the Info panel: beside the title they
//  sat on every reveal of the controls, crowding the one thing a viewer raises
//  the controls to do. The exception is a stream's first reveal. The controls
//  raise themselves once playback starts, so the chips ride that one beside the
//  title, and the viewer sees what they're watching without asking.
//
//  The overlay is unmounted whenever the controls hide, so the memory of which
//  session already had its introduction lives in `shared`, not in its state.
//  Platform-neutral so the rule is tested on macOS; only tvOS uses it.
//

nonisolated struct TVStreamInfoIntro: Equatable {
    enum Placement: Equatable {
        /// The stream's first reveal: beside the title and in the Info panel.
        case besideTitle
        /// Every later reveal: in the Info panel only.
        case infoPanel
    }

    /// The player's one record. Main-actor: only the overlay reads or writes it.
    @MainActor static var shared = TVStreamInfoIntro()

    /// The last viewing session whose first reveal has ended. One is enough:
    /// a session that comes back (zapping A → B → A) is a new load, and gets
    /// its introduction again.
    private var introducedSession: String?

    func placement(for session: String) -> Placement {
        session == introducedSession ? .infoPanel : .besideTitle
    }

    /// The first reveal of `session` has ended: the controls hid, or the
    /// stream changed under them.
    mutating func finish(_ session: String) {
        introducedSession = session
    }
}
