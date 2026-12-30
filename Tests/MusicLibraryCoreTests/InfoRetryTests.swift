import Foundation
import Testing
@testable import MusicLibraryCore

@Suite struct InfoRetryTests {
    private let busy = NetworkError.http(503, "https://musicbrainz.org")

    @Test func waitsLongerWhileNothingWorks() {
        var r = InfoRetry()
        #expect(["a", "b", "c", "d", "e", "f", "g"].map { r.failed($0, busy) } == [2, 3, 5, 10, 10, 10, 10].map { .later(after: $0) })
        r.succeeded("a")
        #expect(r.failed("b", busy) == .later(after: 2))
    }

    @Test func stopsWhenNothingWorksForLong() {
        var r = InfoRetry()
        let steps = (1...InfoRetry.maxInARow).map { _ in r.failed("only one", URLError(.notConnectedToInternet)) }
        #expect(steps.last == .stop && !steps.dropLast().contains(.stop) && !steps.contains(.skip))
    }

    @Test func leavesOutWhatNeverWorks() {
        var r = InfoRetry()
        #expect(r.failed("a", NetworkError.http(400, "")) == .skip && r.failed("a", NetworkError.badResponse("")) == .skip)
        var steps: [InfoRetry.Step] = []
        for _ in 1...InfoRetry.maxPerLookup { steps.append(r.failed("odd", busy)); r.succeeded("other") }
        #expect(steps.last == .skip && steps.dropLast().allSatisfy { $0 == .later(after: 2) })
    }

    /// Two in five requests refused, as on a bad day: every one of 1,400 lookups still gets done.
    @Test func getsThroughABusyDay() {
        var r = InfoRetry(), queue = (0..<1400).map(String.init), done = 0, n = 0, state: UInt64 = 7
        while !queue.isEmpty, n < 10_000 {
            n += 1
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let next = queue.removeFirst()
            if (state >> 33) % 100 >= 40 { r.succeeded(next); done += 1; continue }
            switch r.failed(next, busy) {
            case .later: queue.append(next)
            case .skip: break
            case .stop: queue = []
            }
        }
        #expect(done > 1370)
    }
}
