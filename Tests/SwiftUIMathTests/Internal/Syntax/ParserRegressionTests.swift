import Foundation
import Testing

@testable import SwiftUIMath

@Suite
struct ParserRegressionTests {
  private func parse(_ latex: String) throws -> Math.AtomList {
    var error: Math.ParserError?
    let list = Math.Parser.build(fromString: latex, error: &error)
    try #require(error == nil, "\(latex): \(error?.message ?? "")")
    return try #require(list)
  }

  private func errorCode(_ latex: String) -> Math.ParserError.Code? {
    var error: Math.ParserError?
    #expect(Math.Parser.build(fromString: latex, error: &error) == nil, "\(latex)")
    return error?.code
  }

  private func nuclei(_ list: Math.AtomList?) -> String {
    list?.atoms.map(\.nucleus).joined() ?? ""
  }

  private func table(_ list: Math.AtomList) throws -> Math.Table {
    let atom = try #require(list.atoms.first)
    let content = (atom as? Math.Inner)?.innerList?.atoms.first { $0 is Math.Table } ?? atom
    return try #require(content as? Math.Table)
  }

  // MARK: - Invalid input

  @Test(arguments: [
    "\\cfrac[", "\\cfrac[l", "\\cfrac[x]{1}{2}", "\\begin{pmatrix*}[q]1\\end{pmatrix*}",
  ])
  func incompleteAlignmentIsAnError(latex: String) {
    #expect(errorCode(latex) != nil)
  }

  @Test
  func mismatchedBraceInADegreeIsAnError() {
    #expect(errorCode("\\sqrt[3}{x}") == .mismatchedBraces)
  }

  @Test(arguments: [
    ("{", "}"), ("\\left(", "\\right)"), ("\\sqrt{", "}"), ("\\frac{1}{", "}"), ("x^{", "}"),
    ("\\hat", ""), ("\\sqrt[", "]{x}"), ("\\begin{matrix}", "\\end{matrix}"),
  ])
  func deepNestingIsAnErrorInsteadOfAStackOverflow(open: String, close: String) {
    let latex =
      String(repeating: open, count: 20_000) + "x" + String(repeating: close, count: 20_000)
    #expect(errorCode(latex) == .nestingTooDeep)
  }

  @Test
  func ordinaryNestingIsFine() throws {
    let latex =
      String(repeating: "\\frac{1}{1+", count: 20) + "x" + String(repeating: "}", count: 20)
    #expect(try parse(latex).atoms.count == 1)
  }

  @Test(arguments: [
    "\\begin{matrix}\\sqrt\\cr a\\end{matrix}", "x^\\begin{matrix}a\\\\\\hat\\cr b\\end{matrix}",
    "\\begin{pmatrix}a\\\\\\color{#f00}\\end{pmatrix}", "\\begin{matrix}a_\\\\b\\end{matrix}",
  ])
  func missingArgumentsAtTheEndOfACellDontCrash(latex: String) {
    let list = Math.Parser.build(fromString: latex)
    if let list {
      _ = Math.Parser.atomListToString(list.finalized)
    }
  }

  // MARK: - Commands and characters

  @Test
  func starAfterACommandIsAnOperator() throws {
    let list = try parse("2\\pi*r")
    #expect(nuclei(list) == "2π*r")
    #expect(list.atoms[2].type == .binaryOperator)
  }

  @Test
  func negatedEqualsSign() throws {
    #expect(nuclei(try parse("a\\not=b")) == "a\u{2260}b")
  }

  @Test
  func escapedAmpersandAndMediumSpace() throws {
    #expect(nuclei(try parse("a \\& b")) == "a&b")
    #expect(try parse("a\\:b").atoms[1].type == .space)
  }

  @Test
  func finalSigma() throws {
    #expect(nuclei(try parse("\\varsigma")) == "\u{03C2}")
  }

  @Test
  func boldsymbolIsBoldItalic() throws {
    #expect(try parse("\\boldsymbol{\\alpha}").atoms.first?.fontStyle == .boldItalic)
  }

  // These used to disappear without an error.
  @Test
  func unicodeMathCharactersKeepTheirMeaning() throws {
    let list = try parse("2 × 3 ≤ π − 1")
    #expect(nuclei(list) == "2×3≤π−1")
    #expect(
      list.atoms.map(\.type) == [
        .number, .binaryOperator, .number, .relation, .variable, .binaryOperator, .number,
      ])
  }

  @Test
  func otherUnicodeCharactersAreKept() throws {
    #expect(nuclei(try parse("ℝ 中 д")) == "ℝ中д")
  }

  // MARK: - Text

  @Test(arguments: ["text", "textrm", "textbf", "textit", "textsf", "texttt"])
  func textKeepsSpacesAndPunctuation(command: String) throws {
    let text = "a b: e-mail, 1=2"
    let list = try parse("\\\(command){\(text)}")
    #expect(nuclei(list) == text)
    // A hyphen or colon that is an operator or a relation gets space around it
    #expect(list.atoms.allSatisfy { [.ordinary, .variable, .number].contains($0.type) })
    #expect(Set(list.atoms.map(\.fontStyle)).count == 1)
  }

  @Test
  func accentedLettersTakeTheFontOfTheText() throws {
    #expect(nuclei(try parse("\\text{é}")) == "é")

    // The bold letters have no accented forms, so this one is a bold letter with an accent.
    let accent = try #require(try parse("\\textbf{é}").atoms.first as? Math.Accent)
    #expect(nuclei(accent.innerList) == "e")
    #expect(accent.innerList?.atoms.first?.fontStyle == .bold)
  }

  @Test
  func spaceBeforeATextArgumentIsNotTheArgument() throws {
    #expect(nuclei(try parse("\\text {if} x")) == "ifx")
  }

  // No-break, figure, narrow no-break, thin and em space
  @Test(arguments: ["\u{00A0}", "\u{2007}", "\u{202F}", "\u{2009}", "\u{2003}"])
  func textKeepsSpecialSpaces(space: String) throws {
    for command in ["text", "textbf"] {
      #expect(nuclei(try parse("\\\(command){1\(space)000}")) == "1\(space)000")
      #expect(nuclei(try parse("\\\(command){a \(space)b}")) == "a \(space)b")
    }
  }

  @Test
  func textCollapsesPlainSpaces() throws {
    #expect(nuclei(try parse("\\text{a \t\n  b}")) == "a b")
  }

  @Test
  func mathAfterTextIsMathAgain() throws {
    let list = try parse("\\text{a b} - c")
    #expect(list.atoms.suffix(2).map(\.type) == [.binaryOperator, .variable])
  }

  // MARK: - Tables

  @Test
  func starredMatrixAlignment() throws {
    for (option, alignment) in [
      ("l", Math.Table.ColumnAlignment.left), ("c", .center), ("r", .right),
    ] {
      let list = try parse("\\begin{pmatrix*}[\(option)]1&2\\\\33&44\\end{pmatrix*}")
      let table = try table(list)
      #expect(table.alignments.prefix(2) == [alignment, alignment])
      #expect(nuclei(table.cells[0][0]).contains("[") == false)
    }
  }

  @Test
  func rowSpacingIsNotContent() throws {
    let table = try table(try parse("\\begin{matrix}a\\\\[6pt]b\\\\[ -0.5em ]c\\end{matrix}"))
    #expect(table.cells.map { nuclei($0.first) } == ["a", "b", "c"])
  }

  @Test
  func bracketInANewRowIsContent() throws {
    let table = try table(try parse("\\begin{matrix}a\\\\[x]\\end{matrix}"))
    #expect(nuclei(table.cells[1].first).hasSuffix("[x]"))
  }

  @Test(arguments: ["matrix", "pmatrix", "cases", "aligned", "gather"])
  func trailingRowBreakAddsNoRow(environment: String) throws {
    let body = environment == "gather" ? "a\\\\b" : "a&b\\\\c&d"
    let table = try table(try parse("\\begin{\(environment)}\(body)\\\\ \\end{\(environment)}"))
    #expect(table.numberOfRows == 2)
  }

  @Test(arguments: [
    "\\begin{aligned}x&=\\sum_{\\substack{i\\\\j}}i\\\\y&=2\\end{aligned}",
    "\\begin{pmatrix}\\substack{a\\\\b}&c\\\\d&e\\end{pmatrix}",
  ])
  func rowBreaksInsideBracesDontEndTheOuterRow(latex: String) throws {
    let table = try table(try parse(latex))
    #expect(table.numberOfRows == 2)
    #expect(table.numberOfColumns == 2)
  }

  @Test
  func alignedTakesAnyNumberOfColumns() throws {
    #expect(try table(try parse("\\begin{aligned}a=1\\\\b=2\\end{aligned}")).numberOfColumns == 1)

    let table = try table(
      try parse("\\begin{aligned}a&=1&b&=2\\\\c&=3&d&=4\\end{aligned}"))
    #expect(table.alignments.prefix(4) == [.right, .left, .right, .left])
  }

  // MARK: - Back to LaTeX

  @Test(arguments: [
    "\\begin{aligned}a&=1&b&=2\\\\ c&=3&d&=4\\end{aligned}",
    "\\begin{split}a&=1\\\\ b&=2\\end{split}",
    "\\begin{matrix}a&b\\\\ c&d\\end{matrix}",
  ])
  func writingLaTeXLeavesTheListAlone(latex: String) throws {
    let list = try parse(latex)
    #expect(Math.Parser.atomListToString(list) == latex)
    #expect(Math.Parser.atomListToString(list) == latex)
  }
}
