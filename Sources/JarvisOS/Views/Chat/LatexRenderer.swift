import Foundation

/// Converts LaTeX math expressions to readable Unicode/text for display inside SwiftUI Text views.
/// Handles Greek symbols, binary operators, relations, arrows, superscripts, subscripts, and fractions.
enum LatexRenderer {

    // MARK: - Public API

    /// Convert a LaTeX string to a human-readable Unicode string.
    static func render(_ latex: String) -> String {
        var s = latex.trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip common display-math delimiters
        for pair in [("\\(", ")"), ("\\[", "]")] {
            s = s.replacingOccurrences(of: pair.0, with: "")
                 .replacingOccurrences(of: pair.1, with: "")
        }
        s = processFractions(s)
        s = processSqrt(s)
        s = stripLatexEnvironments(s)
        s = stripBraces(s)
        s = replaceFunctions(s)
        s = replaceSymbols(s)
        s = processSuperSub(s)
        s = cleanLeftRight(s)
        // Collapse excess whitespace
        s = s.replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Fraction

    private static func processFractions(_ s: String) -> String {
        var result = s
        var iterations = 0
        while iterations < 20 {
            guard let range = result.range(of: "\\frac{", options: .literal) else { break }
            let afterNum = String(result[range.upperBound...])
            guard let numClose = findClosingBrace(in: afterNum) else { break }
            let num = String(afterNum.prefix(numClose))
            let afterNumStr = String(afterNum.dropFirst(numClose + 1))
            guard afterNumStr.hasPrefix("{"),
                  let denClose = findClosingBrace(in: String(afterNumStr.dropFirst())) else { break }
            let den = String(afterNumStr.dropFirst().prefix(denClose))
            let replacement = "(\(render(num)))/(\(render(den)))"
            // Compute end index by advancing from range.upperBound by (numClose + 1 + 1 + denClose + 1) characters
            let charsToSkip = numClose + 1 + 1 + denClose + 1
            guard let endIdx = result.index(range.upperBound, offsetBy: charsToSkip, limitedBy: result.endIndex) else { break }
            result.replaceSubrange(range.lowerBound ..< endIdx, with: replacement)
            iterations += 1
        }
        return result
    }

    // MARK: - Sqrt

    private static func processSqrt(_ s: String) -> String {
        var result = s
        var iterations = 0
        while iterations < 20 {
            if let range = result.range(of: "\\sqrt{", options: .literal) {
                let after = String(result[range.upperBound...])
                guard let close = findClosingBrace(in: after) else { break }
                let inner = String(after.prefix(close))
                let charsToSkip = close + 1
                guard let endIdx = result.index(range.upperBound, offsetBy: charsToSkip, limitedBy: result.endIndex) else { break }
                result.replaceSubrange(range.lowerBound ..< endIdx, with: "sqrt(\(render(inner)))")
            } else { break }
            iterations += 1
        }
        return result
    }

    // MARK: - Environments

    private static func stripLatexEnvironments(_ s: String) -> String {
        var result = s
        result = result.replacingOccurrences(of: #"\\begin\{[^}]+\}"#, with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: #"\\end\{[^}]+\}"#,   with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\\\", with: "  ")   // align newlines
        result = result.replacingOccurrences(of: "&", with: " ")        // column sep
        return result
    }

    // MARK: - Braces

    private static func stripBraces(_ s: String) -> String {
        var result = ""
        var iter = s.makeIterator()
        while let c = iter.next() {
            if c == "\\" {
                result.append(c)
                if let next = iter.next() { result.append(next) }
            } else if c == "{" || c == "}" {
                result.append(" ")
            } else {
                result.append(c)
            }
        }
        return result
    }

    // MARK: - Functions

    private static func replaceFunctions(_ s: String) -> String {
        var result = s
        let fns = ["sin","cos","tan","cot","sec","csc","arcsin","arccos","arctan",
                   "sinh","cosh","tanh","log","ln","exp","lim","max","min",
                   "sup","inf","det","dim","ker","gcd","lcm"]
        for fn in fns {
            result = result.replacingOccurrences(of: "\\\(fn)", with: fn)
        }
        return result
    }

    // MARK: - Symbol table

    // swiftlint:disable line_length
    private static let symbolTable: [(String, String)] = [
        // Greek lowercase
        ("\\alpha","α"),("\\beta","β"),("\\gamma","γ"),("\\delta","δ"),
        ("\\epsilon","ε"),("\\varepsilon","ε"),("\\zeta","ζ"),("\\eta","η"),
        ("\\theta","θ"),("\\vartheta","ϑ"),("\\iota","ι"),("\\kappa","κ"),
        ("\\lambda","λ"),("\\mu","μ"),("\\nu","ν"),("\\xi","ξ"),
        ("\\pi","π"),("\\varpi","ϖ"),("\\rho","ρ"),("\\varrho","ϱ"),
        ("\\sigma","σ"),("\\varsigma","ς"),("\\tau","τ"),("\\upsilon","υ"),
        ("\\phi","φ"),("\\varphi","φ"),("\\chi","χ"),("\\psi","ψ"),("\\omega","ω"),
        // Greek uppercase
        ("\\Alpha","Α"),("\\Beta","Β"),("\\Gamma","Γ"),("\\Delta","Δ"),
        ("\\Epsilon","Ε"),("\\Zeta","Ζ"),("\\Eta","Η"),("\\Theta","Θ"),
        ("\\Iota","Ι"),("\\Kappa","Κ"),("\\Lambda","Λ"),("\\Mu","Μ"),
        ("\\Nu","Ν"),("\\Xi","Ξ"),("\\Pi","Π"),("\\Rho","Ρ"),
        ("\\Sigma","Σ"),("\\Tau","Τ"),("\\Upsilon","Υ"),("\\Phi","Φ"),
        ("\\Chi","Χ"),("\\Psi","Ψ"),("\\Omega","Ω"),
        // Large operators
        ("\\sum","Σ"),("\\prod","Π"),("\\coprod","∐"),
        ("\\int","∫"),("\\iint","∬"),("\\iiint","∭"),("\\oint","∮"),
        ("\\partial","∂"),("\\nabla","∇"),
        // Arithmetic
        ("\\infty","∞"),("\\pm","±"),("\\mp","∓"),
        ("\\times","×"),("\\div","÷"),("\\cdot","·"),
        ("\\circ","∘"),("\\bullet","•"),("\\star","⋆"),("\\ast","*"),
        ("\\oplus","⊕"),("\\otimes","⊗"),("\\ominus","⊖"),
        // Logic
        ("\\forall","∀"),("\\exists","∃"),("\\nexists","∄"),
        ("\\neg","¬"),("\\land","∧"),("\\lor","∨"),("\\top","⊤"),("\\bot","⊥"),
        // Relations
        ("\\leq","≤"),("\\geq","≥"),("\\neq","≠"),("\\leqq","≦"),("\\geqq","≧"),
        ("\\ll","≪"),("\\gg","≫"),("\\prec","≺"),("\\succ","≻"),
        ("\\approx","≈"),("\\equiv","≡"),("\\sim","∼"),("\\simeq","≃"),
        ("\\cong","≅"),("\\propto","∝"),("\\perp","⊥"),("\\parallel","∥"),
        ("\\mid","|"),
        // Sets
        ("\\in","∈"),("\\notin","∉"),("\\ni","∋"),
        ("\\subset","⊂"),("\\supset","⊃"),("\\subseteq","⊆"),("\\supseteq","⊇"),
        ("\\cup","∪"),("\\cap","∩"),("\\setminus","∖"),("\\emptyset","∅"),
        // Arrows
        ("\\to","→"),("\\gets","←"),
        ("\\rightarrow","→"),("\\leftarrow","←"),
        ("\\Rightarrow","⇒"),("\\Leftarrow","⇐"),
        ("\\Leftrightarrow","⇔"),("\\leftrightarrow","↔"),
        ("\\uparrow","↑"),("\\downarrow","↓"),
        ("\\Uparrow","⇑"),("\\Downarrow","⇓"),
        ("\\mapsto","↦"),("\\implies","⟹"),("\\iff","⟺"),
        // Brackets
        ("\\langle","⟨"),("\\rangle","⟩"),
        ("\\lfloor","⌊"),("\\rfloor","⌋"),
        ("\\lceil","⌈"),("\\rceil","⌉"),
        // Misc
        ("\\ldots","…"),("\\cdots","⋯"),("\\vdots","⋮"),("\\ddots","⋱"),
        ("\\hbar","ℏ"),("\\ell","ℓ"),("\\Re","ℜ"),("\\Im","ℑ"),
        ("\\aleph","ℵ"),("\\dagger","†"),("\\ddagger","‡"),
        ("\\therefore","∴"),("\\because","∵"),
        ("\\angle","∠"),("\\triangle","△"),("\\square","□"),
        // Formatting (strip or replace with space)
        ("\\quad","  "),("\\qquad","   "),
        ("\\,",""),("\\;",""),("\\:",""),("\\ "," "),("\\!"," "),
        ("\\text",""),("\\mathrm",""),("\\mathbf",""),("\\mathit",""),
        ("\\mathcal",""),("\\mathbb",""),("\\mathsf",""),("\\mathtt",""),
        ("\\boldsymbol",""),("\\overline",""),("\\underline",""),
        ("\\hat",""),("\\tilde",""),("\\bar",""),("\\vec",""),
        ("\\dot",""),("\\ddot",""),("\\widehat",""),("\\widetilde",""),
        ("\\left",""),("\\right",""),
    ]
    // swiftlint:enable line_length

    private static func replaceSymbols(_ s: String) -> String {
        var result = s
        for (latex, unicode) in symbolTable {
            result = result.replacingOccurrences(of: latex, with: unicode)
        }
        return result
    }

    // MARK: - Super / subscript

    private static func processSuperSub(_ s: String) -> String {
        var result = s
        // Handle ^{...} and _{...}
        var changed = true
        var pass = 0
        while changed && pass < 30 {
            changed = false
            if let range = result.range(of: "^{") {
                let after = String(result[range.upperBound...])
                if let close = findClosingBrace(in: after) {
                    let inner = render(String(after.prefix(close)))
                    let charsToSkip = close + 1
                    if let endIdx = result.index(range.upperBound, offsetBy: charsToSkip, limitedBy: result.endIndex) {
                        result.replaceSubrange(range.lowerBound ..< endIdx, with: "^\(inner)")
                        changed = true
                    }
                }
            }
            if let range = result.range(of: "_{") {
                let after = String(result[range.upperBound...])
                if let close = findClosingBrace(in: after) {
                    let inner = render(String(after.prefix(close)))
                    let charsToSkip = close + 1
                    if let endIdx = result.index(range.upperBound, offsetBy: charsToSkip, limitedBy: result.endIndex) {
                        result.replaceSubrange(range.lowerBound ..< endIdx, with: "_\(inner)")
                        changed = true
                    }
                }
            }
            pass += 1
        }
        return result
    }

    private static func cleanLeftRight(_ s: String) -> String {
        s.replacingOccurrences(of: #"\\(left|right)\s*"#, with: "", options: .regularExpression)
    }

    // MARK: - Brace finder

    /// Returns index of the closing `}` matching the first `{` in `s`.
    static func findClosingBrace(in s: String) -> Int? {
        var depth = 0
        for (i, c) in s.enumerated() {
            if c == "{" { depth += 1 }
            else if c == "}" {
                if depth == 0 { return i }
                depth -= 1
            }
        }
        return nil
    }
}
