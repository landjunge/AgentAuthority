import AuthorityCore
import SwiftUI

final class AppState: ObservableObject {
  var history = GraphNavigationHistory()
  var document = DemoData.make() {
    didSet {
      page = "graph"
      history.reset()
      expandedGroups = []
      query = ""
      filter = 0
      chainAnchor = document.nodes.first?.id ?? ""
    }
  }
  var selected = "agent-001"
  var chainAnchor = "agent-001"
  var page = "graph"
  var graphMode = 2
  var filter = 0
  var query = ""
  var expandedGroups: Set<String> = []
  var inputURL: URL?
  var sourceID = "local-run"

  let canvas = GraphCanvas()
  var busy = false { didSet { objectWillChange.send() } }
  @Published var notice = ""
  var left = true, right = true, preferRight = false
  private var tabs: UserDefaults?
  var showLeft = false {
    didSet { tabs?.set(showLeft ? "showbox" : "main", forKey: "showbox.links.tab") }
  }
  var showRight = false {
    didSet { tabs?.set(showRight ? "showbox" : "main", forKey: "showbox.rechts.tab") }
  }
  func restoreTabs(_ defaults: UserDefaults) {
    tabs = nil
    showLeft = (defaults.string(forKey: "showbox.links.tab") ?? "showbox") == "showbox"
    showRight = (defaults.string(forKey: "showbox.rechts.tab") ?? "showbox") == "showbox"
    tabs = defaults
  }
  var searchRequest = 0
  var rows: [GraphNode] {
    let d = document
    let targets = Set(d.edges.filter { $0.relation == "delegates" }.map(\.to))
    return d.nodes.filter { n in
      switch page {
      case "agents": return n.kind == .agent || n.kind == .identity
      case "delegations": return targets.contains(n.id)
      case "evidence": return !n.evidence.isEmpty
      case "findings":
        return n.isWorkflowFinding || [.incomplete, .unknown, .contradictory].contains(n.status)
      default: return [.action, .entry, .process].contains(n.kind)
      }
    }
  }
  var boundary: String {
    L(
      document.isDemo
        ? "boundary.sample" : document.isReportSource ? "boundary.product" : "boundary.live")
  }
  func verdict(_ n: GraphNode) -> ProofStatus {
    n.kind == .agent ? statuses[n.id] ?? n.status : n.status
  }

  var statuses: [String: ProofStatus] = [:]
  var metrics = [Metric(), Metric(), Metric(), Metric()]
  struct Metric {
    var title = "", number = "", caption = ""
    mutating func set(_ key: String, _ value: String, _ note: String) {
      title = L(key)
      number = value
      caption = note
    }
  }
  func panes(_ width: CGFloat) -> (Bool, Bool) {
    if width >= 1256 { return (left, right) }
    if preferRight && right { return (false, true) }
    if left && (width >= 893 || explicitLeft) { return (true, false) }
    return (false, false)
  }
  var explicitLeft = false
  func toggle(_ inspector: Bool, width: CGFloat) {
    let visible = panes(width)
    if inspector {
      right = !visible.1
      preferRight = right
    } else {
      left = !visible.0
      explicitLeft = left
      preferRight = false
    }
    objectWillChange.send()
  }
  init() {
    canvas.onSelect = { [weak self] id in self?.select(id) }
    canvas.onFocus = { [weak self] id in self?.focus(id) }
    canvas.onExpand = { [weak self] id in
      guard let self else { return }
      let group = id.replacingOccurrences(of: "cluster:", with: "")
      guard !self.expandedGroups.contains(group) else { return }
      self.recordNavigation()
      self.expandedGroups.insert(group)
      self.updateGraph(fit: true)
    }
  }
  func select(_ id: String) {
    if !document.trace(chainAnchor).contains(id) {
      if graphMode == 0 { recordNavigation() }
      chainAnchor = id
    }
    selected = id
    if showRight && tabs?.object(forKey: "showbox.rechts.enabled") as? Bool != false {
      showRight = false
    }
    canvas.selected = id
    canvas.needsDisplay = true
    canvas.updateAccessibility()
    if graphMode == 0 { updateGraph(fit: false) }
    objectWillChange.send()
  }
  func change(mode: Int? = nil, proof: Int? = nil) {
    recordNavigation()
    if let mode { graphMode = mode }
    if let proof { filter = proof }
    updateGraph(fit: true)
  }
  var backEnabled: Bool { history.canGoBack }
  var criticalMessageVisible: Bool {
    UIWarningDemo.assessments(for: document).values.contains { $0.outcome == .finding(.critical) }
  }
  var warningIDs: [String] {
    document.isDemo
      ? UIWarningDemo.nodeIDs.filter { id in document.nodes.contains { $0.id == id } }
      : document.nodes.filter(\.isWorkflowFinding).prefix(100).map(\.id)
  }
  var demoCaseCount: Int { document.isDemo ? warningIDs.count : 0 }
  func build() {
    let d = document
    statuses = d.chainStatuses()
    let agents = d.nodes.filter { $0.kind == .agent }
    let delegations = d.edges.filter { $0.relation == "delegates" }
    let actions = d.nodes.filter { $0.kind == .action }
    if d.isDemo {
      let good = actions.filter { statuses[$0.id] == .verified }.count
      metrics[0].set("metric.agents", String(agents.count), L("metric.sampleAgents"))
      metrics[1].set("metric.delegations", String(delegations.count), L("metric.demo"))
      metrics[2].set(
        "metric.chains", String(good),
        L("metric.sampleChains", ["good": String(good), "missing": String(actions.count - good)]))
      metrics[3].set("metric.actions", String(actions.count), L("metric.demo"))
    } else if d.isReportSource {
      metrics[0].set(
        "metric.reported", String(d.totalEntries ?? d.nodes.filter { $0.kind == .entry }.count),
        L("status.reported"))
      metrics[1].set(
        "metric.tasks", String(d.reportedTaskCount ?? d.nodes.filter { $0.kind == .task }.count),
        L("basis.task"))
      let findingsKey =
        d.nodes.contains(where: \.isWorkflowFinding) ? "workflow.reportFindings" : "metric.warnings"
      metrics[2].set(
        findingsKey, String(d.reportedWarningCount ?? d.warnings.count), L(findingsKey))
      metrics[3].set(
        "metric.coverage", d.completeRead == true ? "✓" : "△",
        L(d.completeRead == true ? "metric.complete" : "metric.incomplete"))
    } else {
      metrics[0].set("metric.agents", "—", L("metric.unavailable"))
      metrics[1].set("metric.delegations", "—", L("metric.unavailable"))
      metrics[2].set("metric.chains", "—", L("metric.unavailable"))
      metrics[3].set("metric.actions", String(actions.count), L("metric.kernelOnly"))
    }

    updateGraph(fit: true)
  }
  func updateGraph(fit: Bool) {
    objectWillChange.send()
    let d = document
    var nodes = d.nodes
    var edges = d.edges
    if graphMode == 0 {
      let anchor = d.nodes.contains { $0.id == chainAnchor } ? chainAnchor : selected
      let ids = d.trace(anchor)
      nodes = nodes.filter { ids.contains($0.id) }
      edges = edges.filter { ids.contains($0.from) && ids.contains($0.to) }
    } else if d.isDemo && graphMode == 1 {
      if d.nodes.filter({ $0.kind == .agent }).count > 80 {
        let result = clustered(d)
        nodes = result.0
        edges = result.1
      } else {
        nodes = nodes.filter { [.agent, .identity, .authority].contains($0.kind) }
        let ids = Set(nodes.map(\.id))
        edges = edges.filter { ids.contains($0.from) && ids.contains($0.to) }
      }
    } else if d.isDemo && graphMode == 2 {
      let result = clustered(d)
      nodes = result.0
      edges = result.1
    }
    if filter != 0 {
      let statuses = d.chainStatuses()
      nodes = nodes.filter { node in
        let status = node.kind == .agent ? statuses[node.id] ?? node.status : node.status
        return filter == 1
          ? [.unknown, .incomplete, .contradictory, .reported].contains(status)
          : [.observed, .verified].contains(status)
      }
    }
    if !query.isEmpty {
      let q = query.lowercased()
      nodes = nodes.filter {
        ($0.title + " " + $0.id + " " + $0.facts.map(\.value).joined(separator: " ") + " "
          + $0.evidence.joined(separator: " ")).lowercased().contains(q)
      }
    }
    let ids = Set(nodes.map(\.id))
    edges = edges.filter { ids.contains($0.from) && ids.contains($0.to) }
    canvas.document = d
    canvas.selected = selected
    canvas.setGraph(
      nodes: nodes, edges: edges, fit: fit,
      agentOverview: d.isDemo && graphMode == 1 && !nodes.contains { $0.kind == .cluster })
  }
  private func clustered(_ d: GraphDocument) -> ([GraphNode], [GraphEdge]) {
    var nodes = d.nodes.filter {
      ($0.group == "root") || expandedGroups.contains($0.group) && $0.kind == .agent
    }
    let agents = d.nodes.filter { $0.kind == .agent && $0.group != "root" }
    let groups = Dictionary(grouping: agents, by: \.group)
    let statuses = d.chainStatuses()
    var map: [String: String] = [:]
    for (group, members) in groups {
      if expandedGroups.contains(group) {
        for n in members { map[n.id] = n.id }
        continue
      }
      let id = "cluster:" + group
      for n in members { map[n.id] = id }
      let missing = members.filter { statuses[$0.id] != .verified }.count
      nodes.append(
        GraphNode(
          id: id, kind: .cluster, name: L("graph.clusterCount", ["count": String(members.count)]),
          status: missing > 0 ? .incomplete : .verified, group: group,
          facts: [
            Fact("metric.agents", String(members.count)), Fact("metric.chains", String(missing)),
          ]))
    }
    let ids = Set(nodes.map(\.id))
    var edges: [GraphEdge] = []
    var seen: Set<String> = []
    for e in d.edges {
      let from = map[e.from] ?? e.from
      let to = map[e.to] ?? e.to
      guard from != to, ids.contains(from), ids.contains(to) else { continue }
      let pair = from + ":" + to
      if seen.insert(pair).inserted {
        edges.append(GraphEdge(from, to, e.relation, e.status, evidence: e.evidence))
      } else if let i = edges.firstIndex(where: { $0.from == from && $0.to == to }) {
        edges[i].evidence += e.evidence
        if e.status != .verified { edges[i].status = e.status }
      }
    }
    return (nodes.sorted { $0.id < $1.id }, edges)
  }
  func navigationSnapshot() -> GraphNavigationState {
    GraphNavigationState(
      mode: graphMode, chainAnchor: chainAnchor, selection: selected,
      filter: filter, query: query, expandedGroups: expandedGroups,
      zoom: Double(canvas.scale), panX: Double(canvas.offset.x), panY: Double(canvas.offset.y))
  }
  func recordNavigation() {
    traceUIEvent(
      "record",
      [
        "mode": graphMode, "anchor": chainAnchor, "zoom": Double(canvas.scale),
        "pan_x": Double(canvas.offset.x), "pan_y": Double(canvas.offset.y),
      ])
    history.record(navigationSnapshot())
  }
  func focus(_ id: String) {
    guard document.nodes.contains(where: { $0.id == id }) else { return }
    guard graphMode != 0 || chainAnchor != id else {
      select(id)
      return
    }
    recordNavigation()
    selected = id
    chainAnchor = id
    graphMode = 0
    showRight = false
    updateGraph(fit: true)
  }
  func goBack() {
    guard let previous = history.back() else { return }

    graphMode = previous.mode
    chainAnchor = previous.chainAnchor
    selected = previous.selection
    filter = previous.filter
    query = previous.query
    expandedGroups = previous.expandedGroups

    updateGraph(fit: false)
    canvas.scale = previous.zoom
    canvas.offset = NSPoint(x: previous.panX, y: previous.panY)
    canvas.needsDisplay = true
    canvas.updateAccessibility()
    canvas.onChange?()
  }
}
