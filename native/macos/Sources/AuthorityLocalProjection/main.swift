import AuthorityCore
import Darwin
import Foundation

private struct LocalProjection: Encodable {
    let schema = "agent-authority-local-projection-v1"
    let reportSource: Bool
    let graph: GraphDocument

    init(_ document: GraphDocument) {
        reportSource = document.isReportSource
        var graph = document
        graph.reportSource = nil
        self.graph = graph
    }
}

private func readReport(from input: FileHandle) throws -> Data {
    let limit = ReportProjection.maximumInputBytes
    var report = Data()
    while let chunk = try input.read(upToCount: min(64 * 1024, limit + 1 - report.count)), !chunk.isEmpty {
        report.append(chunk)
        guard report.count <= limit else { throw ModelError.inputTooLarge }
    }
    return report
}

guard CommandLine.arguments.count == 1 else {
    FileHandle.standardError.write(Data("Provide one report on standard input.\n".utf8))
    exit(2)
}

do {
    let report = try readReport(from: .standardInput)
    let document = try ReportProjection.decode(report)
    let response = try JSONEncoder().encode(LocalProjection(document))
    try FileHandle.standardOutput.write(contentsOf: response)
} catch {
    FileHandle.standardError.write(Data("Local report projection failed.\n".utf8))
    exit(1)
}
