import AuthorityNativeProbeSupport
import Foundation
import XCTest
@testable import AuthorityNativeTestHost

final class NativeProbeTests: XCTestCase {
    func testFixtureReportsOnlyKnownLocalKernelFields() throws {
        var fixture = AALocalProcessIdentity()
        fixture.pid = 42
        fixture.parent_pid = 25
        fixture.uid = 501
        fixture.bsd_bytes = 136
        fixture.start_sec = 10
        fixture.start_usec = 7
        fixture.boot_sec = 3
        fixture.pid_version = 12
        fixture.has_bsd_info = true
        fixture.has_boot_time = true
        fixture.has_pid_version = true

        let report = try encoded(fixture)
        XCTAssertEqual(report["schema"] as? String, "agent-authority-local-process-probe-v1")
        XCTAssertEqual(report["pid"] as? Int, 42)
        XCTAssertEqual(report["ppid"] as? Int, 25)
        XCTAssertEqual(report["start_sec"] as? Int, 10)
        XCTAssertEqual(report["start_usec"] as? Int, 7)
        XCTAssertEqual(report["boot_sec"] as? Int, 3)
        XCTAssertEqual(report["pid_version"] as? Int, 12)
        XCTAssertEqual(report["writer_attribution"] as? String, "UNBEKANNT")
        XCTAssertEqual(report["provider_identity"] as? String, "UNBEKANNT")
        XCTAssertNil(report["es_result"])
        XCTAssertNil(report["collector"])
    }

    func testFailedFixtureLookupsCannotAssertStartBootOrProcessVersion() throws {
        var fixture = AALocalProcessIdentity()
        fixture.pid = 42
        fixture.boot_status = -1
        fixture.audit_status = 5
        fixture.start_sec = 10
        fixture.boot_sec = 3
        fixture.pid_version = 12

        let report = try encoded(fixture)
        XCTAssertEqual(report["pid"] as? Int, 42)
        XCTAssertEqual(report["bsd_bytes"] as? Int, 0)
        XCTAssertEqual(report["boot_status"] as? Int, -1)
        XCTAssertEqual(report["audit_status"] as? Int, 5)
        for key in ["ppid", "start_sec", "start_usec", "boot_sec", "pid_version", "es_result"] {
            XCTAssertNil(report[key])
        }
    }

    private func encoded(_ fixture: AALocalProcessIdentity) throws -> [String: Any] {
        let data = try JSONEncoder().encode(NativeProbeEvidence(fixture))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
