import Foundation

enum NotchWaveformNormalizationTests {
    static func run(_ suite: TestSuite) {
        func expect(_ value: Bool, _ message: String) { suite.expect(value, message) }
        var balanced = NotchAudioLevelSupport.Smoother()
        var spectrum: [Double] = []
        for _ in 0..<40 { spectrum = balanced.next([0.65, 0.65, 0.65, 0.65, 0.65, 0.65, 0.65]) }
        expect(spectrum[0] < spectrum[3] && spectrum[3] > 0.4 && spectrum[0] > 0.3,
               "fixed per-band offsets reduce bass dominance without flattening the spectrum")
        var sparse = NotchAudioLevelSupport.Smoother()
        for _ in 0..<40 { spectrum = sparse.next([0.9, 0, 0, 0, 0, 0, 0]) }
        let floor = NotchAudioLevelSupport.Smoother.level(forHeight: NotchAudioLevelSupport.Smoother.lowest)
        expect(spectrum[0] > 0.5 && spectrum.dropFirst().allSatisfy { abs($0 - floor) < 1e-9 },
               "calibration never invents energy above the resting floor in silent bands")
    }
}
