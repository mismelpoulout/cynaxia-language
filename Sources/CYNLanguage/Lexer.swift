import Foundation

public enum TokenKind: Equatable, Sendable {
    case ident(String), int(Int), float(Double), string(String)
    case keyword(String), op(String), eof
}

public struct Token: Sendable {
    public var kind: TokenKind
    public var line: Int
    public var column: Int
    public var newlineBefore: Bool
}

public let cynKeywords: Set<String> = [
    "import", "class", "extends", "func", "var", "let", "const", "if", "else", "while", "for", "in",
    "return", "break", "continue", "true", "false", "null", "try", "catch", "throw", "finally",
    "new", "self", "super", "emit", "on", "private", "static", "and", "or", "not", "as",
]

public struct Lexer {
    let src: [UInt8]
    let file: String
    var i = 0, line = 1, col = 1
    public init(source: String, file: String = "<input>") { src = Array(source.utf8); self.file = file }

    func err(_ code: String, _ msg: String, _ l: Int, _ c: Int) -> CYNError {
        CYNError(Diagnostic(code: code, message: msg, file: file, line: l, column: c))
    }

    mutating func adv() { if src[i] == 10 { line += 1; col = 1 } else { col += 1 }; i += 1 }
    func peek(_ o: Int = 0) -> UInt8 { i + o < src.count ? src[i + o] : 0 }

    public mutating func tokenize() throws -> [Token] {
        var out: [Token] = []
        var nl = false
        while true {
            // whitespace & comments
            while i < src.count {
                let c = src[i]
                if c == 10 { nl = true; adv() }
                else if c == 32 || c == 9 || c == 13 { adv() }
                else if c == 47 && peek(1) == 47 { while i < src.count && src[i] != 10 { adv() } }
                else if c == 35 { while i < src.count && src[i] != 10 { adv() } }
                else if c == 47 && peek(1) == 42 {
                    let (l, cc) = (line, col); adv(); adv()
                    while i < src.count && !(src[i] == 42 && peek(1) == 47) { adv() }
                    if i >= src.count { throw err("E001", "Comentario de bloque sin cerrar", l, cc) }
                    adv(); adv()
                } else { break }
            }
            let (l, c) = (line, col)
            guard i < src.count else { out.append(Token(kind: .eof, line: l, column: c, newlineBefore: true)); return out }
            let ch = src[i]
            func push(_ k: TokenKind) { out.append(Token(kind: k, line: l, column: c, newlineBefore: nl)); nl = false }
            if isAlpha(ch) {
                let s = i; while i < src.count && (isAlpha(src[i]) || isDigit(src[i])) { adv() }
                let w = String(decoding: src[s..<i], as: UTF8.self)
                push(cynKeywords.contains(w) ? .keyword(w) : .ident(w))
            } else if isDigit(ch) {
                let s = i; var isF = false
                while i < src.count && (isDigit(src[i]) || src[i] == 95) { adv() }
                if peek() == 46 && isDigit(peek(1)) { isF = true; adv(); while i < src.count && isDigit(src[i]) { adv() } }
                if peek() == 101 || peek() == 69, isDigit(peek(1)) || ((peek(1) == 45 || peek(1) == 43) && isDigit(peek(2))) {
                    isF = true; adv(); if peek() == 45 || peek() == 43 { adv() }
                    while i < src.count && isDigit(src[i]) { adv() }
                }
                let t = String(decoding: src[s..<i], as: UTF8.self).replacingOccurrences(of: "_", with: "")
                if isF { push(.float(Double(t)!)) }
                else if let v = Int(t) { push(.int(v)) }
                else { throw err("E002", "Entero fuera de rango: \(t)", l, c) }
            } else if ch == 34 {
                adv(); var bytes: [UInt8] = []
                while true {
                    guard i < src.count, src[i] != 10 else { throw err("E003", "String sin cerrar", l, c) }
                    let d = src[i]
                    if d == 34 { adv(); break }
                    if d == 92 {
                        adv(); guard i < src.count else { throw err("E003", "String sin cerrar", l, c) }
                        switch src[i] {
                        case 110: bytes.append(10)
                        case 116: bytes.append(9)
                        case 114: bytes.append(13)
                        case 48: bytes.append(0)
                        case 34: bytes.append(34)
                        case 92: bytes.append(92)
                        default: throw err("E004", "Escape inválido: \\\(String(UnicodeScalar(src[i])))", line, col)
                        }
                        adv()
                    } else { bytes.append(d); adv() }
                }
                push(.string(String(decoding: bytes, as: UTF8.self)))
            } else {
                let three = ["..."], two = ["==", "!=", "<=", ">=", "&&", "||", "+=", "-=", "*=", "/=", "%=", "->", "..", "??"]
                let s3 = String(decoding: src[i..<min(i + 3, src.count)], as: UTF8.self)
                let s2 = String(decoding: src[i..<min(i + 2, src.count)], as: UTF8.self)
                if three.contains(s3) { adv(); adv(); adv(); push(.op(s3)) }
                else if two.contains(s2) { adv(); adv(); push(.op(s2)) }
                else if "+-*/%=<>!(){}[],.:;?".utf8.contains(ch) { adv(); push(.op(String(UnicodeScalar(ch)))) }
                else { throw err("E005", "Carácter inesperado '\(String(decoding: [ch], as: UTF8.self))'", l, c) }
            }
        }
    }
    func isAlpha(_ c: UInt8) -> Bool { (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c >= 128 }
    func isDigit(_ c: UInt8) -> Bool { c >= 48 && c <= 57 }
}
