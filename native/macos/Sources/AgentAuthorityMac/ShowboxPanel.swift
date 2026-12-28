import AppKit
import AuthorityCore
import UniformTypeIdentifiers

enum ShowboxPanelConfig {
  static let defaultBase = "https://v2202608211799501333.goodsrv.de/showbox/v1/"
  static let sides = ["links", "rechts"]

  /// `AGENT_AUTHORITY_SHOWBOX_BASE_URL`: unset = the family Showbox server, empty = tabs switched off.
  /// Only an https feed is accepted.
  static func baseURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL? {
    let raw = (environment["AGENT_AUTHORITY_SHOWBOX_BASE_URL"] ?? defaultBase).trimmingCharacters(
      in: .whitespaces)
    guard !raw.isEmpty, let url = URL(string: raw), url.scheme == "https", url.host != nil,
      url.user == nil, url.password == nil
    else { return nil }
    return url
  }

  /// The only links the panel hands to the default browser: Family sources on GitHub.
  static func isFamilySource(_ url: URL?) -> Bool {
    guard let url, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
      return false
    }
    return parts.scheme == "https" && parts.host == "github.com" && parts.port == nil
      && parts.user == nil && parts.password == nil && parts.path.hasPrefix("/landjunge/")
  }

}
func showboxResourceDirectory() -> URL? {
  if Bundle.main.bundleURL.pathExtension == "app" {
    return Bundle.main.resourceURL?.appendingPathComponent("Showbox")
  }
  return Bundle.module.resourceURL?.appendingPathComponent("Showbox")
}
