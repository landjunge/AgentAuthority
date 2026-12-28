import CoreImage
import SwiftUI

// ProductHeader artwork follow
// KiraBridge 7c9059fe, FamilyShell.swift and FamilyIconInstaller.swift.
enum HeaderProduct: String, CaseIterable {
  case kirabridge, threaddesk
  case fourAllPass = "4allpass"
  case tollgate
  case authority = "agent-authority"
  case kiros

  var name: String {
    switch self {
    case .kirabridge: return "KiraBridge"
    case .threaddesk: return "ThreadDesk"
    case .fourAllPass: return "4AllPass"
    case .tollgate: return "TollGate"
    case .authority: return "Agent Authority"
    case .kiros: return "KirOS"
    }
  }

  func icon(resources: URL?) -> NSImage? {
    let file = self == .kiros ? "KirOS.png" : "np-appbar-\(rawValue)-dark-256.png"
    guard let url = resources?.appendingPathComponent(file), let image = NSImage(contentsOf: url)
    else { return nil }
    return Self.framedArtwork(self == .tollgate ? Self.tollGateArtwork(image) : image, id: rawValue)
  }

  // Top-left source rectangles exclude baked-in borders and compensate for
  // different lettering margins in the pinned 256-unit product artwork.
  private static let artwork: [String: (NSRect, String)] = [
    "kirabridge": (NSRect(x: 40, y: 64, width: 166, height: 147), "fc63ad"),
    "threaddesk": (NSRect(x: 52, y: 60, width: 150, height: 144), "b99cff"),
    "4allpass": (NSRect(x: 42, y: 48, width: 170, height: 159), "6be4f2"),
    "tollgate": (NSRect(x: 51, y: 62, width: 148, height: 144), "e77745"),
    "agent-authority": (NSRect(x: 24, y: 55, width: 199, height: 157), "3b78fc"),
    "kiros": (NSRect(x: 29, y: 73, width: 197, height: 158), "50e18f"),
  ]

  // Map the G's source orange (#eea258) to the brand frame (#e77745).
  // Weight the correction by red minus blue so the white T, neutral mesh
  // and antialiased edges keep their original luminance on neutral pixels.
  private static func tollGateArtwork(_ image: NSImage) -> NSImage {
    guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let space = CGColorSpace(name: CGColorSpace.sRGB)
    else { return image }
    let corrected = CIImage(cgImage: source).applyingFilter(
      "CIColorMatrix",
      parameters: [
        "inputRVector": CIVector(x: 143 / 150, y: 0, z: 7 / 150, w: 0),
        "inputGVector": CIVector(x: -43 / 150, y: 1, z: 43 / 150, w: 0),
        "inputBVector": CIVector(x: -19 / 150, y: 0, z: 169 / 150, w: 0),
      ])
    let context = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space])
    guard let rendered = context.createCGImage(corrected, from: corrected.extent) else {
      return image
    }
    return NSImage(cgImage: rendered, size: image.size)
  }

  private static func framedArtwork(_ image: NSImage, id: String) -> NSImage? {
    guard let (crop, color) = artwork[id] else { return nil }
    image.size = NSSize(width: 256, height: 256)
    let source = NSRect(
      x: crop.minX, y: image.size.height - crop.maxY,
      width: crop.width, height: crop.height)
    let edge = CGFloat(2)
    return NSImage(size: NSSize(width: 36, height: 36), flipped: false) { rect in
      Palette.hex(color).setFill()
      rect.fill()
      image.draw(
        in: rect.insetBy(dx: edge, dy: edge), from: source, operation: .sourceOver, fraction: 1)
      return true
    }
  }

}
struct HeaderName: View {
  let product: HeaderProduct
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    let selected = product == .authority
    let edge =
      selected
      ? Color(nsColor: Palette.brand).opacity(0.5)
      : Color(nsColor: Palette.adaptive("808996", "687381"))
    let shape = RoundedRectangle(cornerRadius: 5)
    Button(action: action) {
      Text(product.name).font(.system(size: 12, weight: .medium))
        .frame(width: 110, height: 25)
        .background(
          shape.fill(
            hovering
              ? Color(nsColor: Palette.adaptive("353940", "c3cad4"))
              : Color(nsColor: Palette.adaptive("25282e", "dce1e8")))
        )
        .overlay(shape.strokeBorder(edge))
        .contentShape(Rectangle())
    }.buttonStyle(.plain)
      .onHover { hovering = $0 }
      .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

// Consume the pinned shared manifest, rather than maintaining a second set of crop rectangles.
struct ProductHeaderAssetManifest: Decodable {
  struct Asset: Decodable {
    let appId: String
    let file: String
    let sha256: String
    let viewport: [Double]
  }
  let version: String
  let files: [Asset]
  static func load() -> ProductHeaderAssetManifest? {
    guard let url = productHeaderResourceURL("networkpunkt-appbar-assets", extension: "json"),
      let data = try? Data(contentsOf: url)
    else { return nil }
    return try? JSONDecoder().decode(Self.self, from: data)
  }
}

func productHeaderResourceURL(_ name: String, extension ext: String?) -> URL? {
  // Packaged apps must resolve their own resources, never a historical checkout fallback.
  if Bundle.main.bundleURL.pathExtension == "app" {
    return Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "ProductHeader")
  }
  return Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "ProductHeader")
}
