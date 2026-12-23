import Foundation
import XCTest
@testable import RexGameCore

final class BrandAudioTests: XCTestCase {
    private func uint16(_ data: Data, _ index: Int) -> UInt16 {
        UInt16(data[index]) | (UInt16(data[index + 1]) << 8)
    }

    private func uint32(_ data: Data, _ index: Int) -> UInt32 {
        UInt32(uint16(data, index)) | (UInt32(uint16(data, index + 2)) << 16)
    }

    private func verifyWave(_ data: Data, duration: Double, file: StaticString = #filePath, line: UInt = #line) {
        guard data.count > 44 else { XCTFail("Missing PCM data", file: file, line: line); return }
        XCTAssertEqual(String(decoding: data[0..<4], as: UTF8.self), "RIFF", file: file, line: line)
        XCTAssertEqual(String(decoding: data[8..<12], as: UTF8.self), "WAVE", file: file, line: line)
        XCTAssertEqual(String(decoding: data[12..<16], as: UTF8.self), "fmt ", file: file, line: line)
        XCTAssertEqual(String(decoding: data[36..<40], as: UTF8.self), "data", file: file, line: line)
        XCTAssertEqual(Int(uint32(data, 4)), data.count - 8, file: file, line: line)
        XCTAssertEqual(uint16(data, 20), 1, file: file, line: line) // integer PCM
        XCTAssertEqual(uint16(data, 22), 1, file: file, line: line) // mono
        XCTAssertEqual(uint32(data, 24), 22_050, file: file, line: line)
        XCTAssertEqual(uint32(data, 28), 44_100, file: file, line: line)
        XCTAssertEqual(uint16(data, 32), 2, file: file, line: line)
        XCTAssertEqual(uint16(data, 34), 16, file: file, line: line)
        XCTAssertEqual(Int(uint32(data, 40)), data.count - 44, file: file, line: line)
        XCTAssertEqual((data.count - 44) / 2, Int(duration * 22_050), file: file, line: line)
        let samples = stride(from: 44, to: data.count - 1, by: 2)
            .map { Int(Int16(bitPattern: uint16(data, $0))) }
        let peak = samples.map(abs).max() ?? 0
        XCTAssertGreaterThan(peak, 1_000, file: file, line: line)
        XCTAssertLessThan(peak, 16_000, file: file, line: line)
        XCTAssertEqual(samples.first, 0, file: file, line: line)
        XCTAssertLessThan(abs(samples.last ?? 999), 8, file: file, line: line)
    }

    func testShortWelcomeChimeIsAudibleAndUnclipped() {
        let data = BrandAudio.startupWave()
        verifyWave(data, duration: 0.96)
        XCTAssertEqual(data, BrandAudio.startupWave())
    }

    func testMenuThemeIsAnOriginalLongerFadedLoop() {
        let data = BrandAudio.menuWave()
        verifyWave(data, duration: 60.0 / 88.0 * 24)
        XCTAssertEqual(data, BrandAudio.menuWave())
        XCTAssertNotEqual(data, BrandAudio.startupWave())
    }

    func testFlameBreathHasDistinctTurbulentAttackAndFadedEmbers() {
        let data = BrandAudio.fireWave()
        verifyWave(data, duration: 0.46)
        XCTAssertEqual(data, BrandAudio.fireWave())
        XCTAssertNotEqual(data, BrandAudio.startupWave())
        XCTAssertNotEqual(data, BrandAudio.menuWave())

        let samples = stride(from: 44, to: data.count - 1, by: 2)
            .map { Int(Int16(bitPattern: uint16(data, $0))) }
        let peak = samples.map(abs).max() ?? 0
        XCTAssertGreaterThan(peak, 5_000)
        XCTAssertLessThanOrEqual(peak, 14_000)
        // Real noise contains markedly more sign changes than the former
        // two low sine notes; the attack is broad-band rather than a beep.
        let crossings = zip(samples, samples.dropFirst()).filter { a, b in
            (a > 0 && b <= 0) || (a < 0 && b >= 0)
        }.count
        XCTAssertGreaterThan(crossings, 1_000)
        func rms(_ region: ArraySlice<Int>) -> Double {
            sqrt(region.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(region.count))
        }
        // Ensure a forceful short attack and an independently audible,
        // smooth decay rather than constant-volume hiss.
        let early = rms(samples.prefix(1_984))
        let tail = rms(samples.suffix(1_984))
        XCTAssertGreaterThan(early, 1_500)
        XCTAssertGreaterThan(tail, 20)
        XCTAssertGreaterThan(early, tail * 8)
    }
}
