import AuthorityCore
import Foundation

struct ProductWriterProjection: Encodable {
    static let maximumBytes = 4 * 1024 * 1024
    let schema = "agent-authority-native-writer-projection-v1"
    let graph: GraphDocument

    static func encode(_ graph: GraphDocument) -> Data? {
        guard graph.source == "macOS-ES-test", !graph.isDemo, !graph.isReportSource,
              graph.nodes.allSatisfy({ ($0.kind == .process || $0.kind == .action) && $0.status == .observed }),
              graph.edges.allSatisfy({ $0.relation == "eventProcess" && $0.status == .observed }),
              (try? graph.validate()) != nil,
              let data = try? JSONEncoder().encode(Self(graph: graph)), data.count <= maximumBytes
        else { return nil }
        return data
    }
}
