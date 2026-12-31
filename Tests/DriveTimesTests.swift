import Foundation
import MapKit
import Testing

private func stop(_ latitude: Double, _ longitude: Double) -> Stop { Stop(stateCode: "NM", name: "", latitude: latitude, longitude: longitude) }

/// Stands in for Apple Maps.
private actor Roads {
    var isDown = false
    var asked = 0
    func setDown(_ down: Bool) { isDown = down }
    func drive(_ from: CLLocationCoordinate2D, _ to: CLLocationCoordinate2D) throws -> Drive {
        asked += 1
        if isDown { throw MKError(.serverFailure) }
        if to.longitude < -157 { throw MKError(.directionsNotFound) }
        // How Apple Maps really answers for Hawaii.
        if to.longitude < -150 { throw MKError(.serverFailure, userInfo: ["MKErrorDirectionsErrorInfoKey": "problemType = \"NOT_REACHABLE\";"]) }
        return Drive(seconds: 3600, meters: 100_000, line: [[from.latitude, from.longitude], [to.latitude, to.longitude]])
    }
}

@MainActor
struct DriveTimesTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "CampadreDriveTests-\(UUID().uuidString)")
    private let roads = Roads()
    let a = stop(35, -106), b = stop(36, -106), c = stop(37, -106), hawaii = stop(20, -156)

    private func times() -> DriveTimes { DriveTimes(folder: folder) { [roads] in try await roads.drive($0, $1) } }

    @Test func looksUpEachDriveOnceAndKeepsIt() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let times = times()
        await times.fill(in: [a, b, c])
        #expect(times.drive(from: a, to: b)?.meters == 100_000 && times.drive(from: b, to: c) != nil && times.drive(from: a, to: c) == nil)
        await times.fill(in: [a, b, c])
        #expect(await roads.asked == 2)
        // The next time the app opens there may be no signal.
        await roads.setDown(true)
        let later = self.times()
        #expect(later.drive(from: a, to: b) == times.drive(from: a, to: b) && later.drive(from: a, to: b) != nil)
    }

    @Test func triesAgainOnceThereIsASignal() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let times = times()
        await roads.setDown(true)
        let filling = Task { await times.fill(in: [a, b], retryAfter: .milliseconds(20)) }
        while !times.isOffline { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(times.drive(from: a, to: b) == nil)
        await roads.setDown(false)
        await filling.value
        #expect(times.drive(from: a, to: b) != nil && !times.isOffline)
    }

    @Test func doesNotKeepAskingWhereThereIsNoRoad() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let times = times()
        await times.fill(in: [a, hawaii])
        #expect(times.isImpossible(from: a, to: hawaii) && !times.isOffline && times.drive(from: a, to: hawaii) == nil)
        await times.fill(in: [a, hawaii])
        #expect(await roads.asked == 1)
        let farther = stop(21, -158)
        await times.fill(in: [a, farther, b])
        #expect(times.isImpossible(from: a, to: farther) && times.drive(from: farther, to: b) != nil)
    }

    @Test func stopsWhenTheTripIsClosed() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let times = times()
        await roads.setDown(true)
        let filling = Task { await times.fill(in: [a, b], retryAfter: .seconds(60)) }
        while !times.isOffline { try? await Task.sleep(for: .milliseconds(5)) }
        filling.cancel()
        await filling.value
    }

    @Test func forgetsDrivesNoTripUses() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let home = StartPoint(name: "Home", address: "", latitude: 41.2345, longitude: -96.5432)
        var data = TravelData.starter
        data.trips = [Trip(name: "Spring", start: .today, stops: [a, b])]
        data.setHome(home)
        let times = times()
        for route in data.routes { await times.fill(in: route) }
        await times.fill(in: [b, c])
        times.keepOnly(data.routes)
        #expect(times.drive(from: home, to: a) != nil && times.drive(from: a, to: b) != nil && times.drive(from: b, to: c) == nil)
        // Nothing about where they live stays on the Mac once it's cleared.
        data = .starter
        times.keepOnly(data.routes)
        #expect(times.drive(from: home, to: a) == nil && self.times().drive(from: home, to: a) == nil)
        #expect(try !String(contentsOf: folder.appending(path: "drives.json"), encoding: .utf8).contains("41.2345"))
    }

    @Test func putsTimesInPlainWords() {
        func text(_ hours: Double) -> String { Drive(seconds: hours * 3600, meters: 0, line: []).text }
        #expect(text(5.6) == "5½ hr drive" && text(3.6) == "3½ hr drive" && text(8.9) == "9 hr drive" && text(1) == "1 hr drive")
        #expect(text(0.42) == "25 min drive" && text(0.01) == "5 min drive" && text(0.94) == "55 min drive" && text(0.96) == "1 hr drive")
        #expect(Drive(seconds: 5.2 * 3600, meters: 0, line: []).hours == 5 && Drive(seconds: 5.3 * 3600, meters: 0, line: []).hours == 5.5)
    }

    @Test func findsTheHalfwayPoint() throws {
        let drive = Drive(seconds: 0, meters: 0, line: [[35, -106], [35, -105], [35, -102]])
        let middle = try #require(drive.halfway)
        #expect(abs(middle.latitude - 35) < 0.01 && abs(middle.longitude - -104) < 0.01)
        #expect(Drive(seconds: 0, meters: 0, line: []).halfway == nil)
        #expect(Drive(seconds: 0, meters: 0, line: [[35, -106]]).halfway?.latitude != nil)
        #expect(Drive(seconds: 0, meters: 0, line: [[35, -106], [35, -106]]).halfway?.latitude != nil)
    }

    @Test func thinsOutLongLinesWithoutChangingTheirShape() {
        let straight = (0 ... 1000).map { MKMapPoint(x: 1e8 + Double($0) * 1000, y: 1e8) }
        #expect(DriveTimes.simplified(straight, within: 60).count == 2)
        var bent = straight
        bent[500].y += 100_000
        let thin = DriveTimes.simplified(bent, within: 60)
        #expect(thin.contains { $0.y == bent[500].y } && thin.count < 8)
        #expect(DriveTimes.simplified([], within: 60).isEmpty)
    }
}
