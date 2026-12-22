import CoreGraphics
import Testing

@testable import SwiftUIMath

@Suite
struct CGColorHexStringTests {
  private static let colors: [(hex: String, rgb: [Int])] = [
    ("#ff8000", [255, 128, 0]),
    ("#FF8000", [255, 128, 0]),
    ("#f00", [255, 0, 0]),
    ("#08f", [0, 136, 255]),
    ("#000000", [0, 0, 0]),
  ]

  @Test(arguments: colors)
  func parsesColors(hex: String, rgb: [Int]) throws {
    let components = try #require(CGColor.fromHexString(hex)?.components)
    #expect(components.map { Int(($0 * 255).rounded()) } == rgb + [255], "\(hex)")
  }

  @Test(arguments: ["", "#", "red", "ff0000", "#ff", "#ff00", "#cc00zz", "#ff0000ff", "#+f0000"])
  func rejectsAnythingElse(hex: String) {
    #expect(CGColor.fromHexString(hex) == nil)
  }
}
