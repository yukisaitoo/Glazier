#if DEBUG
import Foundation

@MainActor
enum ProbeRunner {
    static func run(_ command: ProbeCommand) async {
        let run = ProbeRun()
        switch command.kind {
        case .doctor(let keyTap):
            write(await DoctorProbe.run(keyTap: keyTap), of: run, to: command.output)
        case .commandTab(let step):
            await CommandTabProbe.run(step: step) { write($0, of: run, to: command.output) }
        case .clickEvents(let seconds):
            write(await ClickEventProbe.run(seconds: seconds), of: run, to: command.output)
        }
    }

    private static func write(_ result: some Encodable, of run: ProbeRun, to path: String) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        do {
            try encoder.encode(ProbeResult(result: result, run: run.facts())).write(to: URL(fileURLWithPath: path))
        } catch {
            FileHandle.standardError.write(Data("probe: could not write \(path): \(error)\n".utf8))
        }
    }
}
#endif
