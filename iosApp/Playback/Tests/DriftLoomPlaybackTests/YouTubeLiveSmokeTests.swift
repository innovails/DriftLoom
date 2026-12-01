// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import XCTest
@testable import DriftLoomPlayback

/// Live network check of the real YouTube extraction path. Skipped unless DRIFTLOOM_LIVE_SMOKE=1,
/// so the normal test run stays offline. Run: DRIFTLOOM_LIVE_SMOKE=1 swift test --filter YouTubeLiveSmokeTests
final class YouTubeLiveSmokeTests: XCTestCase {
    /// Long-lived public videos: "Me at the zoo", "Big Buck Bunny" (Blender), "Charlie bit my finger".
    static let videos = ["jNQXAC9IVRw": "zoo", "aqz-KE-bpKQ": "Big Buck Bunny", "_OBlgSz8sSM": "Charlie"]

    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["DRIFTLOOM_LIVE_SMOKE"] == "1" else {
            throw XCTSkip("Set DRIFTLOOM_LIVE_SMOKE=1 to run live YouTube extraction checks")
        }
    }

    func testResolvesPlayableStreams() async throws {
        for (id, titleFragment) in Self.videos.sorted(by: { $0.key < $1.key }) {
            let video = try await YouTubeStreamResolver().resolve(VideoRequest(input: id))
            XCTAssertTrue(video.title.localizedCaseInsensitiveContains(titleFragment), "\(id): unexpected title \(video.title)")
            XCTAssertEqual(video.streamURL.scheme, "https", "\(id): \(video.streamURL)")
            try await assertReachable(video.streamURL, id: id)
            if let audio = video.audioURL { try await assertReachable(audio, id: "\(id) audio") }
            print("LIVE-SMOKE PASS \(id): \(video.title); HLS=\(video.usesHLS); separate audio=\(video.audioURL != nil)")
        }
    }

    func testResolvesAudioOnly() async throws {
        let audio = try await YouTubeStreamResolver().resolveAudio(VideoRequest(input: "jNQXAC9IVRw"))
        let url = try XCTUnwrap(audio?.streamURL, "no audio-only stream")
        try await assertReachable(url, id: "jNQXAC9IVRw audio-only")
    }

    /// Fetches the first KB, as a player would, so signed-but-forbidden URLs fail here.
    private func assertReachable(_ url: URL, id: String) async throws {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("bytes=0-1023", forHTTPHeaderField: "Range")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        XCTAssertTrue([200, 206].contains(status), "\(id): HTTP \(status) for \(url.host ?? "")")
        XCTAssertFalse(data.isEmpty, "\(id): empty body")
    }
}
