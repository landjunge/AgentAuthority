import AuthorityCore
import SwiftUI

struct Inspector: View {
  @ObservedObject var model: AppState
  @State private var raw = false
  private var document: GraphDocument { model.document }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 9) {
        Text(L("inspector.title")).font(.caption).foregroundColor(.secondary)
        if let node = document.nodes.first(where: { $0.id == model.selected }) {
          Text(node.kind.label.uppercased()).font(.caption)
          Text(node.title).font(.title2.bold())
          let verdict = model.verdict(node)
          Text(verdict.label).foregroundColor(Color(nsColor: Palette.status(verdict)))
          Picker("", selection: $raw) {
            Text(L("inspector.chain")).tag(false)
            Text(L("inspector.raw")).tag(true)
          }.labelsHidden().pickerStyle(.segmented)
          Text(model.boundary).foregroundColor(.secondary)
          if node.kind == .action { Text(L("boundary.durable")) }
          warning(node)
          if raw {
            Text(verbatim: Self.json(node)).font(.system(.caption, design: .monospaced))
          } else {
            chain(node)
          }
        } else if model.selected.hasPrefix("cluster:") {
          cluster
        } else {
          Text(L("inspector.empty"))
        }
      }.font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }.id(model.selected)
  }
  static func json(_ node: GraphNode) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return (try? encoder.encode(node)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
  }
  static func warningLines(_ node: GraphNode, _ d: GraphDocument) -> [String] {
    if !d.isDemo && node.isWorkflowFinding {
      return [
        L("workflow.producerConsistency"),
        node.facts.first { $0.labelKey == "workflow.classification" }?.text ?? L("status.unknown"),
        L("workflow.findingBoundary"),
      ]
    }
    let a = UIWarningDemo.assessment(nodeID: node.id, in: d)
    let fields = [
      ("warning.node", node.id),
      ("warning.relationship", a.relationship ?? L("warning.notApplicable")),
      ("warning.time", a.timestamp ?? L("status.unknown")), ("warning.source", L(a.sourceKey)),
      (
        "warning.evidence",
        a.evidence.isEmpty ? L("status.unknown") : a.evidence.joined(separator: ", ")
      ),
    ]
    return [
      (a.isSynthetic ? L("warning.demoPrefix") + " · " : "") + a.outcome.text,
      L("warning.assessability") + ": "
        + L(a.isAssessable ? "warning.assessed" : "warning.notAssessable"), L(a.reasonKey),
    ]
      + fields.map { L($0.0) + ": " + $0.1 } + [L("warning.scope")]
  }
  @ViewBuilder func warning(_ node: GraphNode) -> some View {
    let lines = Self.warningLines(node, document)
    let color =
      node.isWorkflowFinding
      ? Palette.status(node.status)
      : Palette.warningOutcome(UIWarningDemo.assessment(nodeID: node.id, in: document).outcome)
    Divider()
    Text(L("warning.title")).bold()
    ForEach(lines.indices, id: \.self) { i in
      Text(lines[i]).foregroundColor(i == 0 ? Color(nsColor: color) : .primary)
    }
  }
  var cluster: some View {
    let group = String(model.selected.dropFirst(8))
    let members = document.nodes.filter { $0.kind == .agent && $0.group == group }
    let ids = Set(members.map(\.id))
    let edges = document.edges.filter { $0.relation == "delegates" }
    let inside = edges.filter { ids.contains($0.from) && ids.contains($0.to) }.count
    let outside = edges.filter { ids.contains($0.from) != ids.contains($0.to) }.count
    let assessments = UIWarningDemo.assessments(for: document)
    return VStack(alignment: .leading, spacing: 8) {
      Text(L("kind.cluster")).font(.title2)
      Text(L("graph.clusterCount", ["count": String(members.count)]))
      Text(L("field.internalDelegations") + ": \(inside)")
      Text(L("field.externalRelationships") + ": \(outside)")
      Button(L("graph.openCluster")) { model.canvas.onExpand?(model.selected) }
      Text(model.boundary)
      Text(L("warning.title")).bold()
      ForEach(members) { member in
        if let a = assessments[member.id] {
          Button(L("warning.demoPrefix") + " · " + member.title + " · " + a.outcome.text) {
            model.focus(member.id)
          }
          .buttonStyle(.plain).foregroundColor(Color(nsColor: Palette.warningOutcome(a.outcome)))
        } else {
          Button(member.title) { model.focus(member.id) }.buttonStyle(.link)
        }
      }
    }
  }
  func origin(_ node: GraphNode) -> [GraphNode] {
    let d = document
    let anchor = d.trace(model.chainAnchor)
    let trace = anchor.contains(node.id) ? anchor : d.trace(node.id)
    let nodes = d.nodes.filter { trace.contains($0.id) }
    let layout = GraphLayout.make(
      nodes: nodes, edges: d.edges.filter { trace.contains($0.from) && trace.contains($0.to) })
    return nodes.sorted {
      guard let a = layout.positions[$0.id], let b = layout.positions[$1.id] else {
        return $0.id < $1.id
      }
      return a.x == b.x ? a.y < b.y : a.x < b.x
    }
  }
  @ViewBuilder func chain(_ node: GraphNode) -> some View {
    let d = document
    Divider()
    Text(
      L(
        d.isDemo
          ? "inspector.sampleExplanation"
          : d.isReportSource ? "inspector.productExplanation" : "inspector.liveExplanation"))
    Text(L("inspector.selected")).bold()
    ForEach(node.facts.indices, id: \.self) { i in
      let fact = node.facts[i]
      Text(L(fact.labelKey) + ": " + fact.text)
    }
    if !node.evidence.isEmpty {
      Text(L("field.evidence") + ": " + node.evidence.joined(separator: ", "))
    }
    Text(L("inspector.origin")).bold()
    ForEach(origin(node)) { item in
      Button(item.title + " · " + item.kind.label) { model.select(item.id) }
        .buttonStyle(.plain).foregroundColor(Color(nsColor: Palette.status(item.status))).help(
          item.status.label + "\n" + item.id)
    }
    Text(L("inspector.integrity")).bold()
    let qualified = d.isDemo && model.statuses[model.chainAnchor] == .verified
    ForEach(["inspector.signatures", "inspector.binding", "inspector.loss"], id: \.self) { key in
      Text(L(key) + ": " + L(qualified ? "demo.synthetic" : "status.unknown"))
    }
  }
}
