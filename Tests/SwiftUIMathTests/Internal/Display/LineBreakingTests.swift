import CoreGraphics
import CoreText
import Foundation
import Testing

@testable import SwiftUIMath

@Suite
struct LineBreakingTests {
  private static let formulas = [
    "x^{2n}+e^{\\hat{x}}+a+b",
    "\\hat{\\alpha\\beta}+\\hat{x}^2+y+z",
    "a+b+\\sqrt[3]{x+y}+c+d",
    "x=\\frac{-b\\pm\\sqrt{b^2-4ac}}{2a}+c",
    "a+\\sum_{i=1}^{n}x_i^2+\\int_0^1 f(x)\\,dx+\\prod_{i}y_i",
    "\\left(a+b+c+\\frac{d}{e}+f+g+h\\right)+1",
    "f(x)=a_0+\\textcolor{#cc0000}{a_1x+a_2x^2}+\\colorbox{#ffee88}{a_3x^3}+\\overline{abc}",
    "a+b=\\begin{pmatrix}1&2\\\\3&4\\end{pmatrix}+c+d",
    "a+b+x^{\\begin{matrix}a\\\\b\\end{matrix}}+c",
    "a_{1}+b_{\\substack{i\\\\j}}+c^{3}_{4}+d+e+f",
    "\\text{Rappelons la conversion : 1 km équivaut à 1000 m, soit mille mètres exactement.}",
    "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz",
    "f(a,b,c,d,e,f,g,h,i,j,k)=g(a,b,c,d,e)",
  ]

  private func display(
    _ latex: String, maxWidth: CGFloat = 0, style: Math.Style.Level = .display
  ) throws -> Math.DisplayList {
    let font = try #require(Math.PlatformFont(font: Math.Font(name: .latinModern, size: 20)))
    let list = try #require(Math.Parser.build(fromString: latex))
    return try #require(
      Math.Typesetter.createLineForMathList(list, font: font, style: style, maxWidth: maxWidth))
  }

  /// The characters in a display, sorted because wrapping can change the order of the parts.
  private func characters(_ node: Math.DisplayNode?) -> [Character] {
    var result: [Character] = []
    func visit(_ node: Math.DisplayNode?) {
      switch node {
      case let run as Math.DisplayTextRun: result += run.text
      case let list as Math.DisplayList: list.children.forEach(visit)
      case let fraction as Math.DisplayFraction:
        [fraction.numerator, fraction.denominator].forEach(visit)
      case let radical as Math.DisplayRadical: [radical.degree, radical.radicand].forEach(visit)
      case let accent as Math.DisplayAccent: visit(accent.accentee)
      case let line as Math.DisplayLine: visit(line.inner)
      case let op as Math.DisplayLargeOperator:
        [op.nucleus, op.upperLimit, op.lowerLimit].forEach(visit)
      default: break
      }
    }
    visit(node)
    return result.filter { !$0.isWhitespace }.sorted()
  }

  private func isScript(_ node: Math.DisplayNode) -> Bool {
    (node as? Math.DisplayList).map { $0.linePosition != .regular } ?? false
  }

  @Test(arguments: formulas, [60, 90, 130, 180, 250] as [CGFloat])
  func wrappingKeepsEverythingInsideTheWidth(latex: String, maxWidth: CGFloat) throws {
    let natural = try display(latex)
    let wrapped = try display(latex, maxWidth: maxWidth)

    #expect(characters(wrapped) == characters(natural))

    let nodes = wrapped.children
    for node in nodes where node.position.x > 0.01 && !isScript(node) {
      // Only something at the start of a line can be too wide
      #expect(node.position.x + node.width <= maxWidth + 0.01)
    }

    for (index, node) in nodes.enumerated() {
      for other in nodes[(index + 1)...] where !isScript(node) && !isScript(other) {
        let overlap = node.bounds.intersection(other.bounds)
        #expect(overlap.isNull || overlap.width < 0.5 || overlap.height < 0.5)
      }
    }
  }

  @Test(arguments: formulas)
  func wrappingLeavesTheAtomsAlone(latex: String) throws {
    let font = try #require(Math.PlatformFont(font: Math.Font(name: .latinModern, size: 20)))
    let list = try #require(Math.Parser.build(fromString: latex))
    let before = Math.Parser.atomListToString(list)

    let first = Math.Typesetter.createLineForMathList(
      list, font: font, style: .display, maxWidth: 90)
    let second = Math.Typesetter.createLineForMathList(
      list, font: font, style: .display, maxWidth: 90)

    #expect(Math.Parser.atomListToString(list) == before)
    #expect(characters(first) == characters(second))
  }

  @Test(arguments: formulas)
  func enoughRoomGivesTheNaturalLayout(latex: String) throws {
    let natural = try display(latex)
    let wrapped = try display(latex, maxWidth: natural.width + 1)

    #expect(abs(wrapped.width - natural.width) < 0.01)
    #expect(abs(wrapped.ascent - natural.ascent) < 0.01)
    #expect(abs(wrapped.descent - natural.descent) < 0.01)
  }

  @Test
  func longTextWrapsMoreThanOnce() throws {
    let text = Array(repeating: "lorem ipsum", count: 12).joined(separator: " ")
    let wrapped = try display("\\text{\(text)}", maxWidth: 120)

    #expect(Set(wrapped.children.map(\.position.y)).count >= 6)
    #expect(wrapped.children.allSatisfy { $0.position.x == 0 })
    let lines = wrapped.children.compactMap { ($0 as? Math.DisplayTextRun)?.text }
    #expect(lines.joined(separator: " ") == text)
  }

  @Test(arguments: ["\u{00A0}", "\u{2007}", "\u{202F}"])
  func textDoesntBreakAtANoBreakSpace(space: String) throws {
    let number = "1\(space)000\(space)000"
    let text = "a distance of \(number) m is about \(number) steps"
    for maxWidth in stride(from: CGFloat(80), through: 300, by: 20) {
      let wrapped = try display("\\text{\(text)}", maxWidth: maxWidth)
      let lines = wrapped.children.compactMap { ($0 as? Math.DisplayTextRun)?.text }
      #expect(lines.joined(separator: " ") == text)
      #expect(lines.joined(separator: "|").components(separatedBy: number).count == 3)
    }
  }

  // An operator gets its space from kerning, which has to survive the split into lines.
  @Test(arguments: [40, 60, 80, 100, 120, 150] as [CGFloat])
  func operatorsKeepTheirSpacingWhenWrapped(maxWidth: CGFloat) throws {
    let wrapped = try display("ab+cd=ef+gh-ij+kl=mn+op-qr", maxWidth: maxWidth)

    for case let run as Math.DisplayTextRun in wrapped.children {
      let text = run.text as NSString
      for index in 0..<text.length - 1
      where ["+", "=", "\u{2212}"].contains(
        text.substring(with: NSRange(location: index, length: 1)))
      {
        let kern =
          run.attributedString.attribute(
            kCTKernAttributeName as NSAttributedString.Key, at: index, effectiveRange: nil)
          as? NSNumber
        #expect((kern?.doubleValue ?? 0) > 1, "\(run.text) at \(index)")
      }
    }
  }

  // Trying every way to break the content of each level on its own takes exponential time.
  @Test
  func nestedWrappingFinishes() throws {
    let latex =
      String(repeating: "a+\\left(b+", count: 24) + "x" + String(repeating: "\\right)", count: 24)
    #expect(try display(latex, maxWidth: 100).children.isEmpty == false)
  }

  // MARK: - Other layout regressions

  @Test
  func radicalDegreeStaysWithItsRadical() throws {
    let list = try display("a+b+\\sqrt[3]{x}")
    let radical = try #require(list.children.last as? Math.DisplayRadical)
    let degree = try #require(radical.degree)

    #expect(radical.position.x > 30)
    #expect(degree.position.x >= radical.position.x)
    #expect(degree.position.x < radical.position.x + radical.width)
  }

  @Test
  func relationBeforeAColoredFractionHasSpace() throws {
    let plain = try display("x=\\frac{1}{3}")
    let colored = try display("x=\\textcolor{#ff0000}{\\frac{1}{3}}")
    #expect(abs(plain.width - colored.width) < 0.01)
  }

  @Test
  func colorBoxHasABackground() throws {
    let box = try #require(try display("\\colorbox{#ff0000}{x}").children.first)
    #expect(box.localBackgroundColor?.components?.first == 1)
  }

  @Test
  func continuedFractionAlignsItsNumerator() throws {
    func offset(_ latex: String) throws -> CGFloat {
      let fraction = try #require(try display(latex).children.first as? Math.DisplayFraction)
      let numerator = try #require(fraction.numerator)
      return (numerator.position.x - fraction.position.x) / (fraction.width - numerator.width)
    }

    #expect(abs(try offset("\\cfrac[l]{1}{2+x}")) < 0.01)
    #expect(abs(try offset("\\cfrac{1}{2+x}") - 0.5) < 0.01)
    #expect(abs(try offset("\\cfrac[r]{1}{2+x}") - 1) < 0.01)
  }
}
