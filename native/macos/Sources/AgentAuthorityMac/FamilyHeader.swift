import AuthorityCore
import SwiftUI

struct FamilyHeader: View {
  @ObservedObject var model: AppState
  let open: (String) -> Void
  @State private var connection = "unknown"
  @State private var lease: ProductStatusLease?
  private static let icons = Dictionary(
    uniqueKeysWithValues: HeaderProduct.allCases.map {
      (
        $0,
        $0.icon(
          resources: productHeaderResourceURL("KirOS", extension: "png")?
            .deletingLastPathComponent())
      )
    })
  static func version(_ raw: String) -> String {
    let v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    return v.isEmpty || v.hasPrefix("v") ? v : "v" + v
  }
  private var status: String {
    L(
      connection == "confirmed"
        ? "family.collectorConfirmed"
        : connection == "error" ? "family.collectorError" : "family.unknown")
  }
  var body: some View {
    let version = Self.version(
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
    VStack(spacing: 12) {
      HStack(spacing: 4) {
        ForEach(HeaderProduct.allCases, id: \.self) { product in
          Button {
            open(product.rawValue)
          } label: {
            Group {
              if let image = Self.icons[product] ?? nil {
                Image(nsImage: image)
              } else {
                Text(String(product.name.prefix(2)))
              }
            }.frame(width: 44, height: 44).contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityLabel(product.name)
            .help(
              product == .authority ? product.name + " " + version + " · " + status : product.name)
        }
      }.frame(maxWidth: .infinity)
        .overlay(alignment: .topLeading) {
          VStack(alignment: .leading, spacing: 1) {
            (Text("Agent").foregroundColor(Color(nsColor: Palette.wordmark))
              + Text("Authority").foregroundColor(Color(nsColor: Palette.brand))).font(
                .system(size: 28, weight: .bold))
            Text(version).font(.system(size: 11)).foregroundColor(.secondary)
              .accessibilityIdentifier("family.productVersion")
          }.padding(.leading, 16).offset(y: 5)
        }.overlay(alignment: .trailing) {
          Text(model.notice.isEmpty ? status : model.notice).font(.caption).foregroundColor(
            connection == "error" ? .red : .secondary
          )
          .lineLimit(2).frame(maxWidth: 220, alignment: .trailing).padding(.trailing, 16)
        }
      HStack(spacing: 4) {
        ForEach(HeaderProduct.allCases, id: \.self) { product in
          HeaderName(product: product) { open(product.rawValue) }
        }
      }
    }.padding(.top, 12).frame(height: 100, alignment: .top).background(
      Color(nsColor: Palette.surface)
    )
    .onReceive(
      NotificationCenter.default.publisher(for: Notification.Name("AgentAuthorityCollectorStatus"))
        .receive(on: RunLoop.main)
    ) { note in
      guard let code = note.userInfo?["state"] as? String,
        ["confirmed", "error", "unknown"].contains(code)
      else { return }
      connection = code
      lease = ProductStatusLease()
    }
    .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
      if var current = lease {
        if current.expired() {
          connection = "unknown"
          lease = nil
        } else {
          lease = current
        }
      }
    }
  }
}
