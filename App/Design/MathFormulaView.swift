import SwiftUI

/// Rendert abgesetzte LaTeX-Formeln (`$$...$$`, `\[...\]`) 100 % offline, gestochen scharf
/// und nativ in SwiftUI – funktioniert auf iPhone, iPhone Duo, iPad, Mac UND im PDF-Export!
struct MathBlockCard: View {
    @Environment(\.theme) private var theme
    let latex: String
    let hapticsEnabled: Bool
    var isExportMode: Bool = false

    @State private var copied = false

    private var rootNode: LatexMathNode {
        LatexMathParser.parse(latex)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if isExportMode {
                    formulaBody
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        formulaBody
                            .frame(minWidth: 160, alignment: .center)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)

            if !isExportMode {
                Button {
                    PlatformPasteboard.copy(latex)
                    AppHaptics.success(enabled: hapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.2)) {
                        copied = true
                    }
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        await MainActor.run {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                copied = false
                            }
                        }
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(copied ? theme.ok : theme.secondaryText.opacity(0.72))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
                .padding(.trailing, 4)
                .accessibilityLabel("LaTeX-Formel kopieren")
            }
        }
        .frame(maxWidth: .infinity)
        .background(theme.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(theme.border.opacity(0.7), lineWidth: 0.75)
        )
    }

    private var formulaBody: some View {
        let lines = splitLines(rootNode)
        return VStack(alignment: .center, spacing: 10) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, lineNode in
                MathNodeView(node: lineNode, fontSize: 19, color: theme.text, accentColor: theme.accent)
            }
        }
        .padding(.trailing, isExportMode ? 0 : 18)
    }

    private func splitLines(_ node: LatexMathNode) -> [LatexMathNode] {
        guard case .sequence(let children) = node else { return [node] }
        var lines: [[LatexMathNode]] = [[]]
        for child in children {
            if case .lineBreak = child {
                lines.append([])
            } else {
                lines[lines.count - 1].append(child)
            }
        }
        let nonEmpty = lines.filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else { return [node] }
        return nonEmpty.map { $0.count == 1 ? $0[0] : .sequence($0) }
    }
}

/// Rekursiver SwiftUI-Mathe-Renderer (Brüche, Wurzeln, Potenzen, Indizes, Integrale, Summen, Matrizen).
struct MathNodeView: View {
    let node: LatexMathNode
    let fontSize: CGFloat
    let color: Color
    let accentColor: Color
    var forceUpright: Bool = false
    var forceBold: Bool = false

    private var childScale: CGFloat {
        max(11, fontSize * 0.74)
    }

    private var scriptSize: CGFloat {
        max(10, fontSize * 0.64)
    }

    var body: some View {
        switch node {
        case .sequence(let children):
            HStack(alignment: .center, spacing: max(1, fontSize * 0.08)) {
                ForEach(Array(children.enumerated()), id: \.offset) { _, child in
                    MathNodeView(
                        node: child,
                        fontSize: fontSize,
                        color: color,
                        accentColor: accentColor,
                        forceUpright: forceUpright,
                        forceBold: forceBold
                    )
                }
            }

        case .text(let value):
            Text(value)
                .font(mathFont(size: fontSize, italic: false))
                .foregroundStyle(color)
                .fixedSize()

        case .variable(let name):
            Text(name)
                .font(mathFont(size: fontSize, italic: !forceUpright))
                .foregroundStyle(color)
                .fixedSize()

        case .number(let num):
            Text(num)
                .font(mathFont(size: fontSize, italic: false))
                .foregroundStyle(color)
                .fixedSize()

        case .functionName(let name):
            Text(name)
                .font(mathFont(size: fontSize, italic: false))
                .foregroundStyle(color)
                .padding(.horizontal, max(1.5, fontSize * 0.08))
                .fixedSize()

        case .operatorSymbol(let op):
            Text(op)
                .font(mathFont(size: fontSize, italic: false))
                .foregroundStyle(color)
                .padding(.horizontal, max(2.5, fontSize * 0.16))
                .fixedSize()

        case .fraction(let numerator, let denominator):
            VStack(spacing: max(2, fontSize * 0.12)) {
                MathNodeView(
                    node: numerator,
                    fontSize: childScale,
                    color: color,
                    accentColor: accentColor,
                    forceUpright: forceUpright,
                    forceBold: forceBold
                )
                .padding(.horizontal, 4)

                Rectangle()
                    .fill(color.opacity(0.88))
                    .frame(height: max(1.0, fontSize * 0.06))

                MathNodeView(
                    node: denominator,
                    fontSize: childScale,
                    color: color,
                    accentColor: accentColor,
                    forceUpright: forceUpright,
                    forceBold: forceBold
                )
                .padding(.horizontal, 4)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 3)

        case .binomial(let top, let bottom):
            HStack(spacing: 2) {
                ScalableDelimiterView(symbol: "(", color: color)
                VStack(spacing: max(2, fontSize * 0.12)) {
                    MathNodeView(node: top, fontSize: childScale, color: color, accentColor: accentColor)
                    MathNodeView(node: bottom, fontSize: childScale, color: color, accentColor: accentColor)
                }
                .padding(.horizontal, 2)
                ScalableDelimiterView(symbol: ")", color: color)
            }
            .fixedSize()

        case .sqrt(let index, let radicand):
            HStack(alignment: .bottom, spacing: 0) {
                if let index {
                    MathNodeView(node: index, fontSize: max(9, fontSize * 0.54), color: color, accentColor: accentColor)
                        .offset(x: 4, y: -fontSize * 0.48)
                }
                HStack(alignment: .center, spacing: 0) {
                    RadicalSignShape()
                        .stroke(color, style: StrokeStyle(lineWidth: max(1.2, fontSize * 0.075), lineCap: .round, lineJoin: .round))
                        .frame(width: max(10, fontSize * 0.62))
                    VStack(alignment: .leading, spacing: max(1.5, fontSize * 0.09)) {
                        Rectangle()
                            .fill(color)
                            .frame(height: max(1.1, fontSize * 0.065))
                        MathNodeView(
                            node: radicand,
                            fontSize: max(13, fontSize * 0.94),
                            color: color,
                            accentColor: accentColor,
                            forceUpright: forceUpright,
                            forceBold: forceBold
                        )
                        .padding(.horizontal, 3)
                        .padding(.bottom, 1)
                    }
                }
            }
            .fixedSize()

        case .script(let base, let sup, let sub):
            HStack(alignment: .center, spacing: 0.5) {
                MathNodeView(
                    node: base,
                    fontSize: fontSize,
                    color: color,
                    accentColor: accentColor,
                    forceUpright: forceUpright,
                    forceBold: forceBold
                )
                VStack(alignment: .leading, spacing: 0) {
                    if let sup {
                        MathNodeView(node: sup, fontSize: scriptSize, color: color, accentColor: accentColor)
                            .offset(y: sub == nil ? -fontSize * 0.30 : -fontSize * 0.06)
                    }
                    if let sub {
                        MathNodeView(node: sub, fontSize: scriptSize, color: color, accentColor: accentColor)
                            .offset(y: sup == nil ? fontSize * 0.28 : fontSize * 0.06)
                    }
                }
            }
            .fixedSize()

        case .bigOp(let symbol, let lower, let upper):
            VStack(spacing: 1) {
                if let upper {
                    MathNodeView(node: upper, fontSize: max(10, fontSize * 0.58), color: color, accentColor: accentColor)
                }
                Text(symbol)
                    .font(mathFont(
                        size: symbol.count == 1 ? fontSize * 1.48 : fontSize * 1.02,
                        italic: false
                    ))
                    .foregroundStyle(color)
                    .fixedSize()
                if let lower {
                    MathNodeView(node: lower, fontSize: max(10, fontSize * 0.58), color: color, accentColor: accentColor)
                }
            }
            .padding(.horizontal, 3)
            .fixedSize()

        case .delimited(let left, let right, let content):
            HStack(alignment: .center, spacing: 2) {
                if !left.isEmpty {
                    ScalableDelimiterView(symbol: left, color: color)
                }
                MathNodeView(
                    node: content,
                    fontSize: fontSize,
                    color: color,
                    accentColor: accentColor,
                    forceUpright: forceUpright,
                    forceBold: forceBold
                )
                .padding(.vertical, 1)
                if !right.isEmpty {
                    ScalableDelimiterView(symbol: right, color: color)
                }
            }
            .fixedSize()

        case .matrix(let left, let right, let rows):
            HStack(alignment: .center, spacing: 4) {
                if !left.isEmpty {
                    ScalableDelimiterView(symbol: left, color: color)
                }
                Grid(horizontalSpacing: 12, verticalSpacing: 6) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                MathNodeView(
                                    node: cell,
                                    fontSize: max(13, fontSize * 0.88),
                                    color: color,
                                    accentColor: accentColor
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                if !right.isEmpty {
                    ScalableDelimiterView(symbol: right, color: color)
                }
            }
            .fixedSize()

        case .accent(let kind, let content):
            VStack(spacing: 0) {
                if kind == "bar" || kind == "overline" {
                    Rectangle()
                        .fill(color)
                        .frame(height: max(1.0, fontSize * 0.06))
                        .padding(.bottom, 1)
                    MathNodeView(node: content, fontSize: fontSize, color: color, accentColor: accentColor)
                } else if kind == "underline" {
                    MathNodeView(node: content, fontSize: fontSize, color: color, accentColor: accentColor)
                    Rectangle()
                        .fill(color)
                        .frame(height: max(1.0, fontSize * 0.06))
                        .padding(.top, 1)
                } else {
                    Text(accentGlyph(for: kind))
                        .font(.system(size: max(10, fontSize * 0.60)))
                        .foregroundStyle(color)
                        .offset(y: fontSize * 0.20)
                    MathNodeView(node: content, fontSize: fontSize, color: color, accentColor: accentColor)
                }
            }
            .fixedSize()

        case .boxed(let content):
            MathNodeView(node: content, fontSize: fontSize, color: color, accentColor: accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(accentColor.opacity(0.85), lineWidth: 1.4)
                )

        case .styled(let style, let content):
            MathNodeView(
                node: content,
                fontSize: fontSize,
                color: color,
                accentColor: accentColor,
                forceUpright: style == "rm" || style == "bf",
                forceBold: style == "bf"
            )

        case .space(let width):
            Spacer()
                .frame(width: CGFloat(width))

        case .lineBreak:
            EmptyView()
        }
    }

    private func mathFont(size: CGFloat, italic: Bool) -> Font {
        var font = Font.system(size: size, weight: forceBold ? .semibold : .regular, design: .serif)
        if italic {
            font = font.italic()
        }
        return font
    }

    private func accentGlyph(for kind: String) -> String {
        switch kind {
        case "vec": "→"
        case "hat", "widehat": "^"
        case "tilde", "widetilde": "~"
        case "dot": "·"
        case "ddot": "··"
        default: "¯"
        }
    }
}

/// Zeichnet ein sauberes, mitwachsendes Wurzelzeichen (√), das bündig in den oberen Wurzelstrich übergeht.
private struct RadicalSignShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        let h = rect.height
        p.move(to: CGPoint(x: 0, y: h * 0.58))
        p.addLine(to: CGPoint(x: w * 0.24, y: h * 0.50))
        p.addLine(to: CGPoint(x: w * 0.52, y: h * 0.96))
        p.addLine(to: CGPoint(x: w, y: max(0.8, h * 0.03)))
        return p
    }
}

/// Zeichnet elegante, höhenanpassbare Klammern (`(`, `)`, `[`, `]`, `{`, `}`, `|`, `‖`) für Matrizen & große Ausdrücke.
private struct ScalableDelimiterView: View {
    let symbol: String
    let color: Color

    var body: some View {
        switch symbol {
        case "|":
            Rectangle()
                .fill(color.opacity(0.88))
                .frame(width: 1.3)
        case "‖":
            HStack(spacing: 2) {
                Rectangle().fill(color.opacity(0.88)).frame(width: 1.2)
                Rectangle().fill(color.opacity(0.88)).frame(width: 1.2)
            }
        case "[":
            BracketShape(isLeft: true)
                .stroke(color.opacity(0.9), lineWidth: 1.4)
                .frame(width: 6)
        case "]":
            BracketShape(isLeft: false)
                .stroke(color.opacity(0.9), lineWidth: 1.4)
                .frame(width: 6)
        case "(":
            ParenShape(isLeft: true)
                .stroke(color.opacity(0.9), lineWidth: 1.4)
                .frame(width: 7)
        case ")":
            ParenShape(isLeft: false)
                .stroke(color.opacity(0.9), lineWidth: 1.4)
                .frame(width: 7)
        case "{":
            BraceShape(isLeft: true)
                .stroke(color.opacity(0.9), lineWidth: 1.4)
                .frame(width: 8)
        case "}":
            BraceShape(isLeft: false)
                .stroke(color.opacity(0.9), lineWidth: 1.4)
                .frame(width: 8)
        default:
            Text(symbol)
                .font(.system(size: 18, design: .serif))
                .foregroundStyle(color)
        }
    }
}

private struct BracketShape: Shape {
    let isLeft: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        if isLeft {
            p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.minX + 1, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.minX + 1, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        return p
    }
}

private struct ParenShape: Shape {
    let isLeft: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        if isLeft {
            p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.maxY),
                control: CGPoint(x: rect.minX - 1, y: rect.midY)
            )
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addQuadCurve(
                to: CGPoint(x: rect.minX, y: rect.maxY),
                control: CGPoint(x: rect.maxX + 1, y: rect.midY)
            )
        }
        return p
    }
}

private struct BraceShape: Shape {
    let isLeft: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midY = rect.midY
        if isLeft {
            p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY + 6), control: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: midY - 4))
            p.addQuadCurve(to: CGPoint(x: rect.minX + 1, y: midY), control: CGPoint(x: rect.midX, y: midY))
            p.addQuadCurve(to: CGPoint(x: rect.midX, y: midY + 4), control: CGPoint(x: rect.midX, y: midY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 6))
            p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY + 6), control: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: midY - 4))
            p.addQuadCurve(to: CGPoint(x: rect.maxX - 1, y: midY), control: CGPoint(x: rect.midX, y: midY))
            p.addQuadCurve(to: CGPoint(x: rect.midX, y: midY + 4), control: CGPoint(x: rect.midX, y: midY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 6))
            p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.maxY))
        }
        return p
    }
}
