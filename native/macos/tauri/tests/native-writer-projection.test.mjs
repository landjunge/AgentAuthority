import assert from "node:assert/strict";
import { createRequire } from "node:module";
import test from "node:test";

const require = createRequire(import.meta.url);
const { nativeWriterGraph, visibleGraph } = require("../../../../agent_authority/browser_static/app.js");

const graph = {
  schema: "agent-authority-ui-graph-v1",
  source: "macOS-ES-test",
  isDemo: false,
  nodes: [
    { id: "p-50-123-2", kind: "process", status: "observed" },
    { id: "event-0", kind: "action", status: "observed" },
  ],
  edges: [{ from: "p-50-123-2", to: "event-0", relation: "eventProcess", status: "observed" }],
};
const schema = "agent-authority-native-writer-projection-v1";

test("the native writer graph reaches the normal process/action graph", () => {
  const document = nativeWriterGraph({ schema, graph });
  assert.equal(document, graph);
  const visible = visibleGraph(document, { selection: graph.nodes[0].id, mode: 0, filter: 0, query: "", expandedGroups: new Set() });
  assert.deepEqual(visible.nodes.map(({ id }) => id), ["p-50-123-2", "event-0"]);
  assert.equal(visible.edges[0].relation, "eventProcess");
});

test("reports, demo data and foreign envelopes cannot replace the graph through writer delivery", () => {
  for (const payload of [
    { schema: "agent-authority-local-projection-v1", graph },
    { schema, graph: { ...graph, isDemo: true } },
    { schema, graph: { ...graph, reportJSON: "{}" } },
    { schema, graph: { ...graph, source: "some-other-source" } },
    { schema, graph: { ...graph, edges: null } },
  ]) assert.equal(nativeWriterGraph(payload), null);
});
