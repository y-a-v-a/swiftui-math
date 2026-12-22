import CoreGraphics
import Foundation

extension CGColor {
  /// Creates a color from `#rgb` or `#rrggbb`. Anything else isn't a color.
  static func fromHexString(_ hexString: String) -> CGColor? {
    var digits = String(hexString.dropFirst())
    guard hexString.hasPrefix("#"), digits.allSatisfy(\.isHexDigit) else { return nil }

    if digits.count == 3 {
      digits = digits.map { "\($0)\($0)" }.joined()
    }
    guard digits.count == 6, let rgbValue = UInt32(digits, radix: 16) else { return nil }

    return CGColor(
      srgbRed: CGFloat((rgbValue & 0xFF0000) >> 16) / 255.0,
      green: CGFloat((rgbValue & 0x00FF00) >> 8) / 255.0,
      blue: CGFloat(rgbValue & 0x0000FF) / 255.0,
      alpha: 1.0
    )
  }
}
