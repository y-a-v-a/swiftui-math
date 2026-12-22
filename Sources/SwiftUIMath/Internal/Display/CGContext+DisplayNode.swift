import CoreGraphics
import CoreText
import Foundation

extension Math {
  struct DrawingStyle {
    var foregroundColor: CGColor

    /// Whether to fill the box of a `\colorbox`. When the drawing is used as a mask that would hide
    /// what's inside it.
    var fillsBackgrounds = true
  }
}

extension CGContext {
  func draw(_ displayNode: Math.DisplayNode, style: Math.DrawingStyle) {
    var style = style
    style.foregroundColor =
      displayNode.localTextColor
      ?? displayNode.textColor
      ?? style.foregroundColor

    switch displayNode {
    case let list as Math.DisplayList:
      draw(list, style: style)
    case let textRun as Math.DisplayTextRun:
      draw(textRun, style: style)
    case let glyph as Math.DisplayGlyph:
      draw(glyph, style: style)
    case let glyphRun as Math.DisplayGlyphRun:
      draw(glyphRun, style: style)
    case let fraction as Math.DisplayFraction:
      draw(fraction, style: style)
    case let radical as Math.DisplayRadical:
      draw(radical, style: style)
    case let line as Math.DisplayLine:
      draw(line, style: style)
    case let largeOperator as Math.DisplayLargeOperator:
      draw(largeOperator, style: style)
    case let accent as Math.DisplayAccent:
      draw(accent, style: style)
    default:
      break
    }
  }
}

extension CGContext {
  private func draw(_ list: Math.DisplayList, style: Math.DrawingStyle) {
    saveGState()

    translateBy(x: list.position.x, y: list.position.y)
    textPosition = .zero

    if style.fillsBackgrounds, let backgroundColor = list.localBackgroundColor {
      setFillColor(backgroundColor)
      fill(
        CGRect(
          x: 0, y: -list.descent, width: list.width, height: list.ascent + list.descent))
    }

    for child in list.children {
      draw(child, style: style)
    }

    restoreGState()
  }

  private func draw(_ textRun: Math.DisplayTextRun, style: Math.DrawingStyle) {
    let line = CTLineCreateWithAttributedString(textRun.attributedString)

    saveGState()
    setFillColor(style.foregroundColor)
    textPosition = textRun.position
    CTLineDraw(line, self)
    restoreGState()
  }

  private func draw(_ glyph: Math.DisplayGlyph, style: Math.DrawingStyle) {
    guard let platformFont = Math.PlatformFont(font: glyph.font) else {
      return
    }

    saveGState()

    translateBy(x: glyph.position.x, y: glyph.position.y - glyph.shiftDown)
    textPosition = .zero

    setFillColor(style.foregroundColor)

    var cgGlyph = CGGlyph(glyph.glyph)
    var pos = CGPoint.zero
    CTFontDrawGlyphs(platformFont.ctFont, &cgGlyph, &pos, 1, self)

    restoreGState()
  }

  private func draw(_ glyphRun: Math.DisplayGlyphRun, style: Math.DrawingStyle) {
    guard let platformFont = Math.PlatformFont(font: glyphRun.font) else {
      return
    }

    saveGState()

    translateBy(x: glyphRun.position.x, y: glyphRun.position.y - glyphRun.shiftDown)
    textPosition = .zero

    setFillColor(style.foregroundColor)

    var glyphs = glyphRun.glyphs.map { CGGlyph($0) }
    var positions = glyphRun.offsets.map { CGPoint(x: 0, y: $0) }
    CTFontDrawGlyphs(platformFont.ctFont, &glyphs, &positions, glyphs.count, self)

    restoreGState()
  }

  private func draw(_ fraction: Math.DisplayFraction, style: Math.DrawingStyle) {
    if let numerator = fraction.numerator {
      draw(numerator, style: style)
    }
    if let denominator = fraction.denominator {
      draw(denominator, style: style)
    }

    guard fraction.lineThickness > 0 else {
      return
    }

    saveGState()

    setStrokeColor(style.foregroundColor)
    setLineWidth(fraction.lineThickness)

    let lineStart = CGPoint(
      x: fraction.position.x,
      y: fraction.position.y + fraction.linePosition
    )
    let lineEnd = CGPoint(
      x: fraction.position.x + fraction.width,
      y: lineStart.y
    )

    move(to: lineStart)
    addLine(to: lineEnd)
    strokePath()

    restoreGState()
  }

  private func draw(_ radical: Math.DisplayRadical, style: Math.DrawingStyle) {
    if let radicand = radical.radicand {
      draw(radicand, style: style)
    }
    if let degree = radical.degree {
      draw(degree, style: style)
    }

    saveGState()

    setStrokeColor(style.foregroundColor)
    setFillColor(style.foregroundColor)

    translateBy(x: radical.position.x + radical.radicalShift, y: radical.position.y)
    textPosition = .zero

    if let radicalGlyph = radical.radicalGlyph {
      draw(radicalGlyph, style: style)
    }

    let heightFromTop = radical.topKern
    let glyphWidth = radical.radicalGlyph?.width ?? 0
    let radicandWidth = radical.radicand?.width ?? 0
    let lineStart = CGPoint(
      x: glyphWidth,
      y: radical.ascent - heightFromTop - radical.lineThickness / 2
    )
    let lineEnd = CGPoint(x: lineStart.x + radicandWidth, y: lineStart.y)

    setLineWidth(radical.lineThickness)
    setLineCap(.round)
    move(to: lineStart)
    addLine(to: lineEnd)
    strokePath()

    restoreGState()
  }

  private func draw(_ line: Math.DisplayLine, style: Math.DrawingStyle) {
    if let inner = line.inner {
      draw(inner, style: style)
    }

    saveGState()

    setStrokeColor(style.foregroundColor)
    setLineWidth(line.lineThickness)

    let lineStart = CGPoint(x: line.position.x, y: line.position.y + line.lineShiftUp)
    let lineEnd = CGPoint(x: lineStart.x + (line.inner?.width ?? 0), y: lineStart.y)

    move(to: lineStart)
    addLine(to: lineEnd)
    strokePath()

    restoreGState()
  }

  private func draw(_ largeOperator: Math.DisplayLargeOperator, style: Math.DrawingStyle) {
    if let upperLimit = largeOperator.upperLimit {
      draw(upperLimit, style: style)
    }
    if let lowerLimit = largeOperator.lowerLimit {
      draw(lowerLimit, style: style)
    }
    if let nucleus = largeOperator.nucleus {
      draw(nucleus, style: style)
    }
  }

  private func draw(_ accent: Math.DisplayAccent, style: Math.DrawingStyle) {
    if let accentee = accent.accentee {
      draw(accentee, style: style)
    }

    guard let accentGlyph = accent.accent else {
      return
    }

    saveGState()

    translateBy(x: accent.position.x, y: accent.position.y)
    textPosition = .zero
    draw(accentGlyph, style: style)

    restoreGState()
  }
}
