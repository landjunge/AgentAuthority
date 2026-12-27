import AuthorityCore
import Foundation
import XCTest
@testable import AuthorityTauriProductTestHost

final class ProductWriterProjectionTests: XCTestCase {
    private struct Envelope: Decodable {
        let schema: String
        let graph: GraphDocument
    }

    private func writerFixture() -> GraphDocument {
        NativeProjection.make([
            "events": [["event": "write", "pid": 123, "pid_version": 2, "boot_sec": 50,
                        "dev": 1, "inode": 5, "version": 4, "global_sequence": 9]],
            "sequence_available": false, "sequence_gaps": 2, "buffer_dropped": 1,
        ])
    }

    func testNativeWriterProjectionPreservesBoundedObservedEvidence() throws {
        let data = try XCTUnwrap(ProductWriterProjection.encode(writerFixture()))
        let decoded = try JSONDecoder().decode(Envelope.self, from: data)
        XCTAssertEqual(decoded.schema, "agent-authority-native-writer-projection-v1")
        XCTAssertEqual(decoded.graph.nodes.map(\.id), ["p-50-123-2", "event-0"])
        XCTAssertTrue(decoded.graph.nodes.allSatisfy { $0.status == .observed })
        XCTAssertFalse(decoded.graph.nodes.contains { $0.kind == .agent })
        XCTAssertEqual(decoded.graph.edges.map(\.relation), ["eventProcess"])
        XCTAssertNil(decoded.graph.reportJSON)
        XCTAssertEqual(Set(decoded.graph.warnings), ["sequence_unavailable", "sequence_gaps", "buffer_dropped"])
    }

    func testDemoReportsAndInvalidEdgesCannotUseWriterDelivery() {
        var document = writerFixture()
        document.isDemo = true
        XCTAssertNil(ProductWriterProjection.encode(document))
        document = writerFixture()
        document.reportJSON = "another local report"
        XCTAssertNil(ProductWriterProjection.encode(document))
        document = writerFixture()
        document.edges[0].to = "missing-target"
        XCTAssertNil(ProductWriterProjection.encode(document))
        document = writerFixture()
        document.nodes[0].status = .verified
        XCTAssertNil(ProductWriterProjection.encode(document))
    }
}
