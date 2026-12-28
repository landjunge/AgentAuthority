import AuthorityCore
import SwiftUI

struct Workspace: View {
  @ObservedObject var model: AppState
  unowned let app: AppDelegate
  @StateObject private var programs = ProgramSession()
  @StateObject private var playback = StoryPlayback()
  @AppStorage("showbox.links.enabled") var leftTab = true
  @AppStorage("showbox.rechts.enabled") var rightTab = true
  private let pages = [
    "overview", "graph", "agents", "delegations", "actions", "evidence", "findings", "host",
    "settings",
  ]
  private let symbols = [
    "square.grid.2x2", "point.3.connected.trianglepath.dotted", "person.crop.circle", "link", "cpu",
    "doc.text.magnifyingglass", "exclamationmark.triangle", "desktopcomputer", "gearshape",
  ]
  @FocusState private var searching: Bool

  var body: some View {
    VStack(spacing: 0) {
      FamilyHeader(model: model) { if $0 != "agent-authority" { app.switchFamilyProduct($0) } }
      Divider()
      GeometryReader { geo in
        let panes = model.panes(geo.size.width)
        HStack(spacing: 0) {
          if panes.0 {
            side(false)
            Divider()
          }
          center.frame(maxWidth: .infinity, maxHeight: .infinity)
          if panes.1 {
            Divider()
            side(true)
          }
        }
      }
    }.background(Color(nsColor: Palette.background)).accentColor(Color(nsColor: Palette.brand))
  }
  func side(_ right: Bool) -> some View {
    let show = (right ? rightTab : leftTab) && ShowboxPanelConfig.baseURL() != nil
    let binding = Binding(
      get: { right ? model.showRight : model.showLeft },
      set: { value in
        if right { model.showRight = value } else { model.showLeft = value }
        model.objectWillChange.send()
      })
    return VStack(spacing: 0) {
      if show {
        Picker("", selection: binding) {
          Text(L(right ? "showbox.tab.regularRight" : "showbox.tab.regularLeft")).tag(false)
          Text(L(right ? "showbox.side.rechts" : "showbox.side.links")).tag(true)
        }.pickerStyle(.segmented).labelsHidden().padding(10)
        Divider()
      }
      if show && binding.wrappedValue {
        Showbox(section: right ? "films" : "story", sidebar: true).environmentObject(playback)
          .environmentObject(programs)
      } else if right {
        Inspector(model: model)
      } else {
        navigation
      }
    }.frame(width: 292).frame(maxHeight: .infinity, alignment: .top).background(
      Color(nsColor: Palette.surface))
  }
  var navigation: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 4) {
        ForEach(pages.indices, id: \.self) { i in
          if i == 7 {
            Divider().padding(.vertical, 8)
            Text(L("nav.scope")).font(.caption).foregroundColor(.secondary)
            Text(model.document.isDemo ? L("mode.demo") : model.document.source).textSelection(
              .enabled
            ).padding(.bottom)
          }
          Button {
            app.navigate(pages[i])
          } label: {
            Label(L("nav." + pages[i]), systemImage: symbols[i]).padding(9).frame(
              maxWidth: .infinity, alignment: .leading
            )
            .background(
              RoundedRectangle(cornerRadius: 7).fill(
                model.page == pages[i] ? Color.accentColor.opacity(0.18) : .clear)
            ).contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(model.page == pages[i] ? .isSelected : [])
        }
      }.padding(12)
    }
  }
  func icon(_ key: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) { Image(systemName: symbol).frame(width: 17) }.help(L(key))
      .accessibilityLabel(L(key))
  }
  var commands: some View {
    HStack {
      Text(L("nav." + model.page)).font(.title2.bold())
      Spacer()
      if model.busy {
        ProgressView().controlSize(.small)
        Button(L("button.cancel"), action: app.cancelRead)
      } else {
        icon("button.open", "folder", app.openSource)
        icon("button.report", "doc", app.openReport)
        icon("button.refresh", "arrow.clockwise", app.refreshSource)
        icon("button.export", "square.and.arrow.up", app.exportReport)
      }
    }
  }
  var metrics: some View {
    HStack {
      ForEach(model.metrics.indices, id: \.self) { i in
        let metric = model.metrics[i]
        VStack(alignment: .leading, spacing: 1) {
          Text(metric.title).font(.caption)
          Text(metric.number).font(.title2.bold()).monospacedDigit()
          Text(metric.caption).font(.caption2).foregroundColor(.secondary)
        }.lineLimit(1).padding(7).frame(maxWidth: .infinity, alignment: .leading)
          .background(Color(nsColor: Palette.surface), in: RoundedRectangle(cornerRadius: 7)).help(
            metric.title + " · " + metric.caption)
      }
    }
  }
  var graphControls: some View {
    HStack(spacing: 6) {
      icon("button.back", "chevron.left", model.goBack).disabled(!model.backEnabled)
      Picker("", selection: Binding(get: { model.graphMode }, set: { model.change(mode: $0) })) {
        Text(L("graph.chain")).tag(0)
        Text(L("graph.agents")).tag(1)
        Text(L("graph.clusters")).tag(2)
      }.labelsHidden().pickerStyle(.segmented)
      Picker("", selection: Binding(get: { model.filter }, set: { model.change(proof: $0) })) {
        Text(L("graph.all")).tag(0)
        Text(L("graph.missing")).tag(1)
        Text(L("graph.observed")).tag(2)
      }.labelsHidden().frame(maxWidth: 145)
      TextField(
        L("graph.search"),
        text: Binding(
          get: { model.query },
          set: {
            model.query = $0
            model.updateGraph(fit: true)
          })
      )
      .textFieldStyle(.roundedBorder).focused($searching).frame(minWidth: 75)
    }.controlSize(.small)
  }
  var footer: some View {
    HStack {
      Menu(
        L(
          model.document.isDemo
            ? "warning.demoMenu"
            : model.warningIDs.isEmpty ? "warning.notAssessable" : "workflow.reportFindings")
      ) {
        ForEach(model.warningIDs, id: \.self) { id in
          Button(
            model.document.isDemo
              ? L("warning.demoPrefix") + " · "
                + UIWarningDemo.assessment(nodeID: id, in: model.document).outcome.text
              : model.document.nodes.first { $0.id == id }?.title ?? id
          ) { model.focus(id) }
        }
      }.disabled(model.warningIDs.isEmpty).frame(maxWidth: 165)
      Toggle(
        L("warning.pulse"),
        isOn: Binding(
          get: { model.canvas.pulseEnabled },
          set: {
            model.canvas.pulseEnabled = $0
            UserDefaults.standard.set($0, forKey: "warningPulseEnabled")
            model.objectWillChange.send()
          })
      ).help(L("warning.motionHint"))
      Spacer()
      icon("button.zoomOut", "minus") { model.canvas.zoom(1 / 1.15) }
      ZoomReadout(canvas: model.canvas)
      icon("button.zoomIn", "plus") { model.canvas.zoom(1.15) }
      icon("button.fit", "arrow.up.left.and.arrow.down.right", model.canvas.fitGraph)
    }.controlSize(.small).lineLimit(1)
  }
  var center: some View {
    let d = model.document
    let graph = model.page == "graph" || model.page == "overview"
    return VStack(alignment: .leading, spacing: 6) {
      commands
      HStack {
        Text(L(d.isDemo ? "mode.sample" : d.isReportSource ? "mode.product" : "mode.live")).bold()
        Text(
          model.busy
            ? L("source.loading")
            : d.omitted > 0 ? L("graph.hidden", ["count": String(d.omitted)]) : L("app.observer"))
      }.font(.caption).foregroundColor(.secondary).lineLimit(1)
      metrics
      if model.criticalMessageVisible {
        Button {
          app.navigate("graph")
          model.focus("agent-003")
          if !model.panes(app.window.frame.width).1 { app.toggleInspector() }
        } label: {
          Label(L("warning.criticalMessage"), systemImage: "exclamationmark.triangle.fill").font(
            .caption
          ).foregroundColor(Color(nsColor: Palette.risk)).lineLimit(1)
        }.buttonStyle(.plain).help(L("warning.criticalMessage"))
      }
      if graph {
        graphControls
        GraphSurface(canvas: model.canvas).frame(minHeight: 100, maxHeight: .infinity)
        footer
      }
      Text(L("activity.title")).font(.headline)
      Activity(model: model).frame(minHeight: 65, maxHeight: graph ? 155 : .infinity)
    }.padding(12).onChange(of: model.searchRequest) { _ in searching = true }
  }
}
private struct GraphSurface: NSViewRepresentable {
  let canvas: GraphCanvas
  func makeNSView(context: Context) -> GraphCanvas { canvas }
  func updateNSView(_ view: GraphCanvas, context: Context) {}
}
private struct ZoomReadout: View {
  let canvas: GraphCanvas
  @State var zoom = 100
  var body: some View {
    Text("\(zoom)%").font(.caption.monospacedDigit()).frame(width: 36)
      .onAppear {
        zoom = Int(canvas.scale * 100)
        canvas.onChange = { [weak canvas] in
          DispatchQueue.main.async { zoom = Int((canvas?.scale ?? 1) * 100) }
        }
      }.onDisappear { canvas.onChange = nil }
  }
}
private struct Activity: View {
  @ObservedObject var model: AppState
  var body: some View {
    let rows = model.rows
    return Table(
      rows,
      selection: Binding<String?>(
        get: { model.selected }, set: { if let id = $0 { model.select(id) } })
    ) {
      TableColumn(L("activity.kind")) { Text($0.kind.label) }.width(min: 60, ideal: 90)
      TableColumn(L("activity.name")) { Text($0.title).help($0.title) }.width(min: 90, ideal: 190)
      TableColumn(L("activity.status")) { item in
        let proof = model.verdict(item)
        Text(proof.label).foregroundColor(Color(nsColor: Palette.status(proof))).help(proof.label)
      }.width(min: 80, ideal: 130)
      TableColumn(L("field.instance")) { Text($0.id).help($0.id) }.width(min: 60, ideal: 100)
      TableColumn(L("activity.evidence")) { node in
        let evidence = node.evidence.joined(separator: ", ")
        Text(evidence).help(evidence)
      }.width(min: 60, ideal: 120)
    }.font(.caption).accessibilityLabel(L("activity.title"))
  }
}
