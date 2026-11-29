import Foundation
import SwiftUI

nonisolated enum PlayerEngineKind: String, CaseIterable, Identifiable {
    case vlcKit
    case ksPlayer
    case avPlayer
    /// The default everywhere but visionOS, which doesn't link it.
    case aetherEngine
    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .vlcKit: "VLCKit"
        case .ksPlayer: "KSPlayer"
        case .avPlayer: "AVPlayer"
        case .aetherEngine: "AetherEngine"
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .vlcKit: "VLCKit 4 is VLC's native engine. Plays virtually any format and codec, with hardware-accelerated 4K HDR, Picture in Picture, and the broadest IPTV compatibility."
        case .ksPlayer: "KSPlayer is a powerful third-party player that supports a wide range of formats, including those commonly used in IPTV streams."
        case .avPlayer: "Native Apple player. Best for HLS and MP4. But does not support many formats used in IPTV streams."
        case .aetherEngine: "An FFmpeg engine that hands the picture to Apple's own video pipeline, with fast live channel changes and in-place recovery when a live source drops."
        }
    }

    /// The default engine, and the primary of the default priority list
    /// (`PlayerEnginePriority.available()`): AetherEngine, then KSPlayer,
    /// VLCKit and AVPlayer. visionOS, which doesn't link AetherEngine, starts
    /// at KSPlayer.
    static var defaultValue: PlayerEngineKind {
        #if os(visionOS)
            .ksPlayer
        #else
            .aetherEngine
        #endif
    }
}

/// How much the in-player stream-information caption spells out. A two-level
/// preset rather than per-element toggles: Simple carries programme context
/// (playlist, EPG), Advanced adds the technical
/// readout as chips (quality, codec, HDR, frame rate, sound, bitrate, engine).
nonisolated enum StreamInfoDetailLevel: String, CaseIterable, Identifiable {
    case simple
    case advanced

    var id: String {
        rawValue
    }

    var title: LocalizedStringResource {
        switch self {
        case .simple: "Simple"
        case .advanced: "Advanced"
        }
    }

    var footer: LocalizedStringResource {
        switch self {
        case .simple: "Shows the playlist and what's on now."
        case .advanced: "Adds the picture quality, HDR, frame rate, sound format, bitrate, and playback engine."
        }
    }
}

/// The ordered list of engines the player tries, from most to least preferred.
/// Playback starts with the first engine and falls back to the next whenever an
/// engine can't start a stream (see `FullScreenPlayerView`). Persisted as a
/// comma-separated list of `PlayerEngineKind` raw values under
/// `PlayerSettings.enginePriorityKey`.
enum PlayerEnginePriority {
    /// Decode the stored priority into a complete, de-duplicated engine list.
    /// Falls back to the legacy single-engine key (then the default order)
    /// when no priority list has been stored yet, so an upgrade keeps the
    /// user's previously chosen engine.
    ///
    /// AetherEngine leads any order saved before it existed — one that doesn't
    /// name it at all. Once an order names it (the viewer moved it, or saved
    /// any order since), that order stands. Nothing is written back here.
    ///
    /// Only engines `available` on this device are listed. The stored list
    /// itself (synced between devices) keeps the others: see `merging`.
    static func resolve(
        priorityRaw: String,
        legacyEngineRaw: String,
        available: [PlayerEngineKind] = PlayerEnginePriority.available()
    ) -> [PlayerEngineKind] {
        var order = decode(priorityRaw)
        if order.isEmpty, let legacy = PlayerEngineKind(rawValue: legacyEngineRaw) {
            order = [legacy]
        }
        if !order.contains(.aetherEngine) {
            order.insert(.aetherEngine, at: 0)
        }
        return normalized(order, available: available)
    }

    /// The engines this device plays with, in the default order. visionOS
    /// doesn't link AetherEngine.
    static func available() -> [PlayerEngineKind] {
        let all: [PlayerEngineKind] = [.aetherEngine, .ksPlayer, .vlcKit, .avPlayer]
        #if os(visionOS)
            return all.filter { $0 != .aetherEngine }
        #else
            return all
        #endif
    }

    /// `visible`, reordered on this device, written back into the stored list
    /// without dropping the engines this device doesn't show: each keeps its
    /// place, and the visible ones fill the other places in their new order.
    static func merging(_ visible: [PlayerEngineKind], into storedRaw: String) -> [PlayerEngineKind] {
        let full = normalized(decode(storedRaw).isEmpty ? visible : decode(storedRaw))
        var reordered = normalized(visible, available: full.filter(visible.contains)).makeIterator()
        return full.map { visible.contains($0) ? reordered.next() ?? $0 : $0 }
    }

    /// Parse the comma-separated raw value into engines, dropping any token that
    /// doesn't name a known engine.
    static func decode(_ raw: String) -> [PlayerEngineKind] {
        raw.split(separator: ",").compactMap { PlayerEngineKind(rawValue: String($0)) }
    }

    static func encode(_ list: [PlayerEngineKind]) -> String {
        list.map(\.rawValue).joined(separator: ",")
    }

    /// Keep the given order but ensure every engine appears exactly once: drop
    /// duplicates, then append any engine missing from the list in `available`
    /// order. Guarantees the priority list is always complete even if a new
    /// engine is added to `PlayerEngineKind` after the user stored their order.
    static func normalized(
        _ order: [PlayerEngineKind],
        available: [PlayerEngineKind] = [.aetherEngine, .ksPlayer, .vlcKit, .avPlayer]
    ) -> [PlayerEngineKind] {
        var seen = Set<PlayerEngineKind>()
        var result: [PlayerEngineKind] = []
        for kind in order where available.contains(kind) && seen.insert(kind).inserted {
            result.append(kind)
        }
        for kind in available where seen.insert(kind).inserted {
            result.append(kind)
        }
        return result
    }
}

/// The ordered list of language codes a viewer prefers for a track kind, most
/// preferred first. Persisted as a comma-separated raw string under
/// `PlayerSettings.Language`'s keys, because `@AppStorage` cannot bind
/// `[String]`. An empty list means no preference at all: track selection is
/// left exactly as the container asks for it.
nonisolated enum PreferredLanguageList {
    /// Parse the comma-separated raw value into language codes.
    static func decode(_ raw: String) -> [String] {
        normalized(raw.split(separator: ",").map(String.init))
    }

    static func encode(_ list: [String]) -> String {
        normalized(list).joined(separator: ",")
    }

    /// Keep the given order, trimmed of whitespace, without empty tokens or
    /// case-insensitive duplicates.
    static func normalized(_ codes: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for code in codes {
            let trimmed = code.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }
}

enum PlayerSettings {
    nonisolated static let engineKey = "player.engine"

    /// Ordered engine fallback list — see `PlayerEnginePriority`. Stored as a
    /// comma-separated list of `PlayerEngineKind` raw values.
    nonisolated static let enginePriorityKey = "player.enginePriority"

    /// Raw value of the `ExternalPlayer` streams are handed off to; any value
    /// that doesn't name a player (including the empty default) keeps playback
    /// in the built-in player.
    static let externalPlayerKey = "player.externalPlayer"
    /// Where a stream opens on macOS: a player window of its own (the
    /// default) or the library window it was started from. Device-local. See
    /// `MacPlayerPresentation`.
    nonisolated static let macPlayerPresentationKey = "player.macPresentation"

    /// Raw value of the `ExternalPlayerScope` the hand-off is limited to —
    /// VOD, live TV, or both. Unset (or unrecognised) means VOD only; see
    /// `ExternalPlayerScope.default`.
    static let externalPlayerScopeKey = "player.externalPlayerScope"

    /// Raw value of the `LiveSurfMode` up and down on the remote follow while a
    /// live channel is playing. Unset (or unrecognised) means the channel
    /// rocker; see `LiveSurfMode.default`.
    nonisolated static let liveSurfModeKey = "player.liveSurfMode"

    /// Whether swipes across the Siri Remote's touch surface drive the player's
    /// directional actions — channel surfing, the channel browser, the last
    /// channel, and summoning the controls. On by default, which is how the
    /// player has always behaved and how tvOS reads everywhere else; off leaves
    /// those actions to a click on the remote's direction buttons, for viewers
    /// who change channel by brushing the surface. tvOS only — see
    /// `RemoteDirectionGate` for how the two are told apart.
    nonisolated static let tvRemoteSwipesKey = "player.tvRemoteSwipes"

    static let tvRemoteSwipesDefault = true

    /// Whether swipe input is honoured, read off `UserDefaults` directly (so the
    /// player host needn't hold an `@AppStorage` that would re-render the whole
    /// player tree when toggled).
    static var tvRemoteSwipesEnabled: Bool {
        UserDefaults.standard.bool(tvRemoteSwipesKey, default: tvRemoteSwipesDefault)
    }

    // MARK: - Playback behaviour

    /// Engine-independent playback preferences for episodic content. Both default
    /// on, matching the behaviour viewers expect from a binge-friendly player.
    enum Playback {
        /// Automatically start the next episode once the current one finishes.
        nonisolated static let autoPlayNextKey = "player.autoPlayNext"
        /// Surface a focused "Next Episode" button once the current episode is
        /// near its end — IntroDB's outro window when one is known and plausible,
        /// otherwise the final 10% capped at two minutes, never before 90%.
        nonisolated static let showNextEpisodeButtonKey = "player.showNextEpisodeButton"
        /// Surface a "Skip Intro" / "Skip Recap" button while the playhead sits
        /// inside an intro or recap window known to IntroDB (TV episodes only).
        /// The IntroDB fetch this gates is shared with `showNextEpisodeButton`:
        /// the same response also carries the outro window that sets when the
        /// Next Episode button arms, so either toggle being on triggers it.
        nonisolated static let showSkipIntroButtonKey = "player.showSkipIntroButton"
        /// Turn an iPhone to landscape, and hold it there, while the player is
        /// open; portrait again once it closes. iPhone only — see
        /// `PlayerOrientationLock`. Unrelated to `KSPlayer.autoRotateKey`, which
        /// rotates the picture by the stream's rotation metadata. Per device,
        /// so not in `AccountSettingsSync`.
        nonisolated static let rotateToLandscapeKey = "player.rotateToLandscape"

        static let autoPlayNextDefault = true
        static let showNextEpisodeButtonDefault = true
        static let showSkipIntroButtonDefault = true
        static let rotateToLandscapeDefault = false

        /// Whether the skip-intro affordance is enabled, read off `UserDefaults`
        /// directly (so the player host needn't hold an `@AppStorage` that would
        /// re-render the whole player tree when toggled).
        static var showSkipIntroButton: Bool {
            UserDefaults.standard.bool(showSkipIntroButtonKey, default: showSkipIntroButtonDefault)
        }

        /// Whether the next-episode affordance is enabled, read off `UserDefaults`
        /// directly for the same reason as `showSkipIntroButton`.
        static var showNextEpisodeButton: Bool {
            UserDefaults.standard.bool(showNextEpisodeButtonKey, default: showNextEpisodeButtonDefault)
        }

        /// Whether the player turns the iPhone to landscape, read off
        /// `UserDefaults` directly for the same reason as `showSkipIntroButton`.
        static var rotateToLandscape: Bool {
            UserDefaults.standard.bool(rotateToLandscapeKey, default: rotateToLandscapeDefault)
        }
    }

    // MARK: - Stream information

    /// The in-player stream-information caption. On by default off tvOS, where
    /// it rides the controls overlay and so is only visible while they are; on
    /// tvOS the programme line is part of the player chrome, the Advanced chips
    /// live in the Info panel (beside the title on a stream's first reveal),
    /// and `enabled` is never consulted.
    enum StreamInfo {
        nonisolated static let enabledKey = "player.streamInfo.enabled"
        nonisolated static let detailLevelKey = "player.streamInfo.detailLevel"

        /// On: the caption only appears with the controls, which are already a
        /// deliberate tap away, so it costs nothing to a viewer who never wants
        /// it and needs no discovery from one who does. tvOS ignores this.
        static let enabledDefault = true

        /// Advanced on tvOS, which already showed a technical caption
        /// (`4K · H264 · 24 fps`) before the chips; Simple elsewhere,
        /// where the caption is new and shares space with the transport controls.
        static var detailLevelDefault: StreamInfoDetailLevel {
            #if os(tvOS)
                .advanced
            #else
                .simple
            #endif
        }

        /// Whether the caption is shown, read off `UserDefaults` directly (so the
        /// player host needn't hold an `@AppStorage` that would re-render the
        /// whole player tree when toggled).
        static var isEnabled: Bool {
            UserDefaults.standard.bool(enabledKey, default: enabledDefault)
        }

        /// How much the caption spells out, read off `UserDefaults` directly for
        /// the same reason as `isEnabled`.
        static var detailLevel: StreamInfoDetailLevel {
            guard let raw = UserDefaults.standard.string(forKey: detailLevelKey) else {
                return detailLevelDefault
            }
            return StreamInfoDetailLevel(rawValue: raw) ?? detailLevelDefault
        }
    }

    // MARK: - Preferred track languages

    /// Engine-independent preferred audio track languages: an ordered list of
    /// bare language codes (`de` matches a `de-AT` track), stored
    /// comma-separated — see `PreferredLanguageList`.
    ///
    /// Defaults to EMPTY, which means Automatic: playback tries the device's
    /// preferred system languages in order and keeps the container's selection
    /// when none are available.
    nonisolated enum Language {
        /// Ordered preferred audio languages.
        static let preferredAudioLanguagesKey = "player.preferredAudioLanguages"

        /// Empty: use the device's preferred languages automatically.
        static let preferredAudioLanguagesDefault = ""
    }

    /// Legacy top-level key for VLC's deinterlace toggle, kept stable so the
    /// preference survives this option being moved under the VLC engine area.
    static let deinterlaceKey = "player.deinterlace"

    /// Default deinterlacing state.
    ///
    /// Off on iOS/tvOS: interlaced H.264 can't use VideoToolbox there (it aborts
    /// on interlaced content) and falls back to software decode, so the lighter
    /// default is to show frames woven rather than add a software deinterlace
    /// pass on top. Combing may be visible on motion; the software decoder is
    /// run multithreaded (see VLCPlayerCoordinator.applyMediaOptions) so either
    /// way it can keep up. On by default on macOS, where VideoToolbox handles
    /// deinterlacing in hardware.
    static var deinterlaceDefault: Bool {
        #if os(tvOS) || os(iOS)
            false
        #else
            true
        #endif
    }

    // MARK: - VLCKit options

    /// Storage keys and defaults for the VLCKit engine. Every libvlc option the
    /// player applies is surfaced as a user setting; the defaults reproduce the
    /// values the engine previously hard-coded.
    enum VLC {
        static let hardwareDecodeKey = "player.vlc.hardwareDecode"
        static let decodeThreadsKey = "player.vlc.decodeThreads"
        static let skipFramesKey = "player.vlc.skipFrames"
        static let dropLateFramesKey = "player.vlc.dropLateFrames"
        static let httpReconnectKey = "player.vlc.httpReconnect"
        static let deinterlaceModeKey = "player.vlc.deinterlaceMode"
        static let liveBufferKey = "player.vlc.liveBuffer"
        static let vodBufferKey = "player.vlc.vodBuffer"
        static let clockJitterKey = "player.vlc.clockJitter"
        static let clockSynchroKey = "player.vlc.clockSynchro"

        static let hardwareDecodeDefault = true
        /// 0 == let FFmpeg pick (`auto`).
        static let decodeThreadsDefault = 0
        static let skipFramesDefault = true
        static let dropLateFramesDefault = true
        static let httpReconnectDefault = true
        /// Network/live caching for live streams, in milliseconds.
        static let liveBufferDefault = 3000
        /// Network/file caching for on-demand streams, in milliseconds.
        static let vodBufferDefault = 1500

        /// Every persisted VLCKit option key, including the legacy top-level
        /// deinterlace toggle surfaced in the VLC options. Used to wipe the
        /// stored values so each `@AppStorage` binding reverts to its default.
        static var allKeys: [String] {
            [
                hardwareDecodeKey, decodeThreadsKey, skipFramesKey, dropLateFramesKey,
                httpReconnectKey, deinterlaceModeKey, liveBufferKey, vodBufferKey,
                clockJitterKey, clockSynchroKey, PlayerSettings.deinterlaceKey
            ]
        }

        /// Clear every stored VLCKit option so the engine and its settings UI
        /// fall back to the built-in defaults.
        static func resetToDefaults() {
            let defaults = UserDefaults.standard
            for key in allKeys {
                defaults.removeObject(forKey: key)
            }
        }
    }

    // MARK: - KSPlayer options

    /// Storage keys and defaults for the KSPlayer engine, mapped 1:1 onto
    /// `KSOptions` fields. Defaults match `KSOptions`' own defaults except where
    /// the app deliberately diverged (asynchronous decompression on, so the
    /// hardware path actually engages — see the KSPlayer hardware-decode gate;
    /// subtitle auto-select off, so playback doesn't start with subtitles
    /// showing on every open).
    enum KSPlayer {
        static let hardwareDecodeKey = "player.ks.hardwareDecode"
        static let asyncDecompressionKey = "player.ks.asyncDecompression"
        static let secondOpenKey = "player.ks.secondOpen"
        static let accurateSeekKey = "player.ks.accurateSeek"
        static let loopPlayKey = "player.ks.loopPlay"
        static let systemProxyKey = "player.ks.systemProxy"
        static let autoDeinterlaceKey = "player.ks.autoDeinterlace"
        static let autoRotateKey = "player.ks.autoRotate"
        static let adaptiveKey = "player.ks.adaptive"
        static let noBufferKey = "player.ks.noBuffer"
        static let codecLowDelayKey = "player.ks.codecLowDelay"
        static let autoPipKey = "player.ks.autoPip"
        static let autoSelectSubtitleKey = "player.ks.autoSelectSubtitle"
        static let liveBufferKey = "player.ks.liveBuffer"
        static let vodBufferKey = "player.ks.vodBuffer"
        static let maxBufferKey = "player.ks.maxBuffer"
        static let primaryEngineKey = "player.ks.primaryEngine"

        static let hardwareDecodeDefault = true
        static let asyncDecompressionDefault = true
        static let secondOpenDefault = false
        static let accurateSeekDefault = false
        static let loopPlayDefault = false
        static let systemProxyDefault = true
        static let autoDeinterlaceDefault = false
        static let autoRotateDefault = true
        static let adaptiveDefault = true
        static let noBufferDefault = false
        static let codecLowDelayDefault = false
        static let autoPipDefault = true
        static let autoSelectSubtitleDefault = false
        /// Minimum forward buffer for live streams, in seconds.
        static let liveBufferDefault = 4
        /// Minimum forward buffer for on-demand streams, in seconds.
        static let vodBufferDefault = 8
        /// Maximum buffer, in seconds.
        static let maxBufferDefault = 30
        /// Ceiling on the maximum buffer for catch-up (timeshift) streams, in
        /// seconds. KSPlayer reads ahead in bursts: it stops once the buffer
        /// passes the maximum and resumes only below half of it, so a large
        /// maximum means long idle gaps between fast reads. Catch-up archive
        /// servers can drop the connection across that pattern, and FFmpeg's
        /// byte-range resume then lands at the start of the archive's current
        /// chunk (a minute), replaying it. A small cap keeps reads steady.
        nonisolated static let catchupMaxBuffer = 10

        /// Every persisted KSPlayer option key. Used to wipe the stored values
        /// so each `@AppStorage` binding reverts to its default.
        static var allKeys: [String] {
            [
                hardwareDecodeKey, asyncDecompressionKey, secondOpenKey, accurateSeekKey,
                loopPlayKey, systemProxyKey, autoDeinterlaceKey, autoRotateKey,
                adaptiveKey, noBufferKey, codecLowDelayKey, autoPipKey,
                autoSelectSubtitleKey, liveBufferKey, vodBufferKey, maxBufferKey,
                primaryEngineKey
            ]
        }

        /// Clear every stored KSPlayer option so the engine and its settings UI
        /// fall back to the built-in defaults.
        static func resetToDefaults() {
            let defaults = UserDefaults.standard
            for key in allKeys {
                defaults.removeObject(forKey: key)
            }
        }
    }
}
