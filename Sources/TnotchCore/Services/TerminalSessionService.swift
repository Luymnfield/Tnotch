import AppKit
import Foundation

public enum TerminalANSIColor: Equatable, Sendable {
    case normal
    case black
    case red
    case green
    case yellow
    case blue
    case magenta
    case cyan
    case white
    case brightBlack
    case brightRed
    case brightGreen
    case brightYellow
    case brightBlue
    case brightMagenta
    case brightCyan
    case brightWhite
}

public struct TerminalSpan: Equatable, Sendable {
    public var text: String
    public var color: TerminalANSIColor
    public var isBold: Bool
    public var isDim: Bool

    public init(text: String, color: TerminalANSIColor = .normal, isBold: Bool = false, isDim: Bool = false) {
        self.text = text
        self.color = color
        self.isBold = isBold
        self.isDim = isDim
    }
}

public struct TerminalLine: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var spans: [TerminalSpan]

    public var plainText: String {
        spans.map(\.text).joined()
    }

    public init(id: UUID = UUID(), spans: [TerminalSpan] = []) {
        self.id = id
        self.spans = spans
    }
}

/// Pure, deterministic ANSI/VT100 terminal output buffer for clean rendering inside the notch.
public struct TerminalBuffer: Sendable {
    public private(set) var lines: [TerminalLine] = [TerminalLine()]
    public private(set) var cursorLineIndex: Int = 0
    public private(set) var currentColor: TerminalANSIColor = .normal
    public private(set) var isBold: Bool = false
    public private(set) var isDim: Bool = false
    public private(set) var latestTitle: String?

    private enum ParseState {
        case ground
        case escape
        case csi(String)
        case osc(String, sawEsc: Bool)
        case charset
    }

    private var state: ParseState = .ground
    private var currentRowChars: [(Character, TerminalANSIColor, Bool, Bool)] = []
    private var cursorColumn: Int = 0
    private let maxLines: Int

    public init(maxLines: Int = 300) {
        self.maxLines = max(20, maxLines)
    }

    public mutating func feed(_ chunk: String) {
        for scalar in chunk.unicodeScalars {
            let ch = Character(scalar)
            switch state {
            case .ground:
                handleGroundChar(ch, scalar: scalar)
            case .escape:
                handleEscapeChar(ch)
            case .csi(var buf):
                if scalar.value >= 0x40 && scalar.value <= 0x7E {
                    handleCSI(params: buf, final: ch)
                    state = .ground
                } else {
                    buf.append(ch)
                    if buf.count > 64 {
                        state = .ground
                    } else {
                        state = .csi(buf)
                    }
                }
            case .osc(var buf, let sawEsc):
                if sawEsc && ch == "\\" {
                    handleOSC(buf)
                    state = .ground
                } else if scalar.value == 0x07 {
                    handleOSC(buf)
                    state = .ground
                } else if scalar.value == 0x1B {
                    state = .osc(buf, sawEsc: true)
                } else {
                    buf.append(ch)
                    if buf.count > 512 {
                        state = .ground
                    } else {
                        state = .osc(buf, sawEsc: false)
                    }
                }
            case .charset:
                state = .ground
            }
        }
        syncCurrentRow()
    }

    public mutating func clear() {
        lines = [TerminalLine()]
        cursorLineIndex = 0
        currentRowChars = []
        cursorColumn = 0
    }

    private mutating func handleGroundChar(_ ch: Character, scalar: UnicodeScalar) {
        switch scalar.value {
        case 0x1B: // ESC
            state = .escape
        case 0x0A: // LF
            syncCurrentRow()
            commitNewLine()
        case 0x0D: // CR
            cursorColumn = 0
        case 0x08, 0x7F: // BS / DEL
            if cursorColumn > 0 {
                cursorColumn -= 1
                if cursorColumn < currentRowChars.count {
                    currentRowChars.remove(at: cursorColumn)
                }
            }
        case 0x09: // TAB
            let spaces = 4 - (cursorColumn % 4)
            for _ in 0..<spaces {
                insertPrintable(" ")
            }
        case 0x00...0x1F:
            // Ignore non-printable control characters like BEL (0x07)
            break
        default:
            insertPrintable(ch)
        }
    }

    private mutating func handleEscapeChar(_ ch: Character) {
        switch ch {
        case "[":
            state = .csi("")
        case "]":
            state = .osc("", sawEsc: false)
        case "(", ")", "*", "+":
            state = .charset
        case "M", "7", "8", "=":
            state = .ground
        default:
            state = .ground
        }
    }

    private mutating func handleCSI(params: String, final: Character) {
        switch final {
        case "m":
            applySGR(params)
        case "K":
            let mode = Int(params) ?? 0
            if mode == 0 {
                if cursorColumn < currentRowChars.count {
                    currentRowChars.removeSubrange(cursorColumn..<currentRowChars.count)
                }
            } else if mode == 2 {
                currentRowChars.removeAll()
                cursorColumn = 0
            }
        case "J":
            let mode = Int(params) ?? 0
            if mode == 2 || mode == 3 {
                clear()
            }
        case "G":
            let col = max(1, Int(params) ?? 1) - 1
            cursorColumn = col
            while currentRowChars.count < cursorColumn {
                currentRowChars.append((" ", .normal, false, false))
            }
        case "C":
            let delta = max(1, Int(params) ?? 1)
            cursorColumn += delta
            while currentRowChars.count < cursorColumn {
                currentRowChars.append((" ", .normal, false, false))
            }
        case "D":
            let delta = max(1, Int(params) ?? 1)
            cursorColumn = max(0, cursorColumn - delta)
        default:
            break
        }
    }

    private mutating func handleOSC(_ payload: String) {
        // OSC 0 / 1 / 2 sets window/tab title; OSC 7 reports current working directory
        if let semi = payload.firstIndex(of: ";") {
            let code = String(payload[..<semi])
            let value = String(payload[payload.index(after: semi)...])
            if code == "0" || code == "2" {
                latestTitle = value
            } else if code == "7", let url = URL(string: value), !url.path.isEmpty {
                latestTitle = url.path
            }
        }
    }

    private mutating func applySGR(_ raw: String) {
        let codes = raw.isEmpty ? [0] : raw.split(separator: ";").compactMap { Int($0) }
        var i = 0
        while i < codes.count {
            let code = codes[i]
            switch code {
            case 0:
                currentColor = .normal
                isBold = false
                isDim = false
            case 1:
                isBold = true
            case 2:
                isDim = true
            case 22:
                isBold = false
                isDim = false
            case 30: currentColor = .black
            case 31: currentColor = .red
            case 32: currentColor = .green
            case 33: currentColor = .yellow
            case 34: currentColor = .blue
            case 35: currentColor = .magenta
            case 36: currentColor = .cyan
            case 37: currentColor = .white
            case 39: currentColor = .normal
            case 90: currentColor = .brightBlack
            case 91: currentColor = .brightRed
            case 92: currentColor = .brightGreen
            case 93: currentColor = .brightYellow
            case 94: currentColor = .brightBlue
            case 95: currentColor = .brightMagenta
            case 96: currentColor = .brightCyan
            case 97: currentColor = .brightWhite
            case 38:
                // Extended 256-color or RGB: map cleanly to nearest semantic accent
                if i + 2 < codes.count && codes[i + 1] == 5 {
                    currentColor = map256Color(codes[i + 2])
                    i += 2
                } else if i + 4 < codes.count && codes[i + 1] == 2 {
                    currentColor = .cyan
                    i += 4
                }
            default:
                break
            }
            i += 1
        }
    }

    private func map256Color(_ idx: Int) -> TerminalANSIColor {
        switch idx {
        case 1, 9, 160...196: return .red
        case 2, 10, 34...48, 82...85: return .green
        case 3, 11, 178...220: return .yellow
        case 4, 12, 24...33, 63...75: return .blue
        case 5, 13, 127...171: return .magenta
        case 6, 14, 37...51, 80...87: return .cyan
        case 232...244: return .brightBlack
        case 245...255: return .white
        default: return .normal
        }
    }

    private mutating func insertPrintable(_ ch: Character) {
        while currentRowChars.count < cursorColumn {
            currentRowChars.append((" ", .normal, false, false))
        }
        let cell = (ch, currentColor, isBold, isDim)
        if cursorColumn < currentRowChars.count {
            currentRowChars[cursorColumn] = cell
        } else {
            currentRowChars.append(cell)
        }
        cursorColumn += 1
    }

    private mutating func syncCurrentRow() {
        var spans: [TerminalSpan] = []
        for (ch, color, bold, dim) in currentRowChars {
            if let last = spans.last, last.color == color, last.isBold == bold, last.isDim == dim {
                spans[spans.count - 1].text.append(ch)
            } else {
                spans.append(TerminalSpan(text: String(ch), color: color, isBold: bold, isDim: dim))
            }
        }
        if cursorLineIndex < lines.count {
            lines[cursorLineIndex].spans = spans
        }
    }

    private mutating func commitNewLine() {
        lines.append(TerminalLine())
        cursorLineIndex = lines.count - 1
        currentRowChars = []
        cursorColumn = 0
        if lines.count > maxLines {
            let overflow = lines.count - maxLines
            lines.removeFirst(overflow)
            cursorLineIndex = max(0, lines.count - 1)
        }
    }
}

@MainActor
public final class TerminalSessionService: ObservableObject {
    @Published public private(set) var lines: [TerminalLine] = []
    @Published public private(set) var isRunning = false
    @Published public private(set) var currentDirectory: String
    @Published public var commandDraft = ""

    public private(set) var commandHistory: [String] = []
    private var historyCursor: Int?

    private var buffer = TerminalBuffer(maxLines: 300)
    private var process: Process?
    private var inputPipe: Pipe?
    private var outputPipe: Pipe?

    public init(initialDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path) {
        self.currentDirectory = initialDirectory
    }

    public static func demo() -> TerminalSessionService {
        let svc = TerminalSessionService(initialDirectory: "/Users/yy/智能体/ToolulaNotch")
        var demoBuffer = TerminalBuffer()
        demoBuffer.feed("\u{1B}[36mToolulaNotch\u{1B}[0m \u{1B}[90mmain\u{1B}[0m \u{1B}[32m❯\u{1B}[0m swift test\n")
        demoBuffer.feed("Test Suite 'TnotchTests.xctest' passed (8 tests, 0 failures in 0.11s)\n")
        demoBuffer.feed("\u{1B}[36mToolulaNotch\u{1B}[0m \u{1B}[90mmain\u{1B}[0m \u{1B}[32m❯\u{1B}[0m ./build_app.sh\n")
        demoBuffer.feed("\u{1B}[32m✓\u{1B}[0m Signed build/Tnotch.app (1.0.0)\n")
        demoBuffer.feed("\u{1B}[36mToolulaNotch\u{1B}[0m \u{1B}[90mmain\u{1B}[0m \u{1B}[32m❯\u{1B}[0m ")
        svc.buffer = demoBuffer
        svc.lines = demoBuffer.lines
        svc.isRunning = true
        return svc
    }

    public var displayDirectory: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if currentDirectory == home { return "~" }
        if currentDirectory.hasPrefix(home + "/") {
            return "~/" + currentDirectory.dropFirst(home.count + 1)
        }
        return currentDirectory
    }

    public func startIfNeeded() {
        guard process == nil || process?.isRunning == false else { return }
        startSession()
    }

    public func startSession() {
        stopSession()
        buffer.clear()
        lines = buffer.lines

        let inPipe = Pipe()
        let outPipe = Pipe()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/script")
        proc.arguments = ["-q", "/dev/null", "/bin/zsh", "-f", "-i"]
        proc.currentDirectoryURL = URL(fileURLWithPath: currentDirectory, isDirectory: true)
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = outPipe

        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPaths = [
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "\(home)/.local/bin",
            "\(home)/.cargo/bin"
        ]
        let existingPath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        let combinedPaths = (extraPaths + existingPath.split(separator: ":").map(String.init))
        var seenPaths = Set<String>()
        env["PATH"] = combinedPaths.filter { seenPaths.insert($0).inserted }.joined(separator: ":")
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["COLUMNS"] = "84"
        env["LINES"] = "14"
        env["PROMPT_EOL_MARK"] = ""
        env["PS1"] = "%F{cyan}%1~%f %F{green}❯%f "
        proc.environment = env

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            let chunk = String(decoding: data, as: UTF8.self)
            Task { @MainActor in
                self?.consumeOutput(chunk)
            }
        }

        proc.terminationHandler = { [weak self] _ in
            Task { @MainActor in
                self?.isRunning = false
                self?.outputPipe?.fileHandleForReading.readabilityHandler = nil
            }
        }

        do {
            try proc.run()
            self.process = proc
            self.inputPipe = inPipe
            self.outputPipe = outPipe
            self.isRunning = true
        } catch {
            buffer.feed("\u{1B}[31mFailed to launch zsh: \(error.localizedDescription)\u{1B}[0m\n")
            lines = buffer.lines
            isRunning = false
        }
    }

    public func stopSession() {
        outputPipe?.fileHandleForReading.readabilityHandler = nil
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        process = nil
        inputPipe = nil
        outputPipe = nil
        isRunning = false
    }

    public func submitCommand(_ rawCommand: String? = nil) {
        startIfNeeded()
        let cmd = (rawCommand ?? commandDraft).trimmingCharacters(in: .newlines)
        if rawCommand == nil {
            commandDraft = ""
        }
        if !cmd.trimmingCharacters(in: .whitespaces).isEmpty {
            if commandHistory.last != cmd {
                commandHistory.append(cmd)
            }
        }
        historyCursor = nil
        writeToPTY(cmd + "\n")
    }

    /// Appends clipboard text to the command draft (without running it).
    public func pasteFromClipboard(_ pasteboard: NSPasteboard = .general) {
        guard let text = pasteboard.string(forType: .string)?
            .trimmingCharacters(in: .newlines), !text.isEmpty else { return }
        commandDraft += text
    }

    public func sendInterrupt() {
        writeToPTY("\u{03}")
    }

    public func sendClear() {
        buffer.clear()
        lines = buffer.lines
        writeToPTY("\u{0C}")
    }

    public func recallPreviousHistory() {
        guard !commandHistory.isEmpty else { return }
        if let cursor = historyCursor {
            historyCursor = max(0, cursor - 1)
        } else {
            historyCursor = commandHistory.count - 1
        }
        if let idx = historyCursor {
            commandDraft = commandHistory[idx]
        }
    }

    public func recallNextHistory() {
        guard let cursor = historyCursor else { return }
        if cursor + 1 < commandHistory.count {
            historyCursor = cursor + 1
            commandDraft = commandHistory[cursor + 1]
        } else {
            historyCursor = nil
            commandDraft = ""
        }
    }

    public func allOutputText() -> String {
        lines.map(\.plainText).joined(separator: "\n")
    }

    private func writeToPTY(_ text: String) {
        guard let handle = inputPipe?.fileHandleForWriting,
              let data = text.data(using: .utf8) else {
            return
        }
        try? handle.write(contentsOf: data)
    }

    private func consumeOutput(_ chunk: String) {
        buffer.feed(chunk)
        lines = buffer.lines
        if let title = buffer.latestTitle, title.hasPrefix("/") {
            currentDirectory = title
        }
    }

    deinit {
        outputPipe?.fileHandleForReading.readabilityHandler = nil
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
    }
}
