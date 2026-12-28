import XCTest

@testable import AgentAuthorityMac

final class ShowboxFamilyTests: XCTestCase {
  func testAuthorityChapterAndBundledVectorPrograms() throws {
    let library = ShowboxLibrary()
    let shared = StoryPlayback()
    XCTAssertEqual(
      try XCTUnwrap(library.chapters.dropFirst(shared.chapter).first).id, "agent-authority")
    let film = try XCTUnwrap(library.films.first { $0.produkt == "Agent Authority" })
    XCTAssertNotNil(library.frame(film, time: 1))
    let help = ShowboxLibrary.resources.appendingPathComponent("hilfe-agent-authority.json")
    let guide = try JSONSerialization.jsonObject(with: Data(contentsOf: help)) as? [String: Any]
    XCTAssertFalse(try XCTUnwrap(guide?["gruppen"] as? [Any]).isEmpty)
  }
  func testOnlyFamilySourcesOnGitHubLeaveThePanel() {
    XCTAssertTrue(
      ShowboxPanelConfig.isFamilySource(
        URL(string: "https://github.com/landjunge/AgentAuthority/pull/80")))
    for refused in [
      "http://github.com/landjunge/x", "https://github.com/other/x",
      "https://u@github.com/landjunge/x",
      "https://github.com.example.org/landjunge/x", "file:///landjunge/x",
    ] {
      XCTAssertFalse(ShowboxPanelConfig.isFamilySource(URL(string: refused)), refused)
    }
  }
}
