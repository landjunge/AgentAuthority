import assert from "node:assert/strict";
import { createHash, webcrypto } from "node:crypto";
import test from "node:test";
import { collectLegacyShowbox, readLegacyShowbox } from "../../../../agent_authority/browser_static/legacy-showbox.mjs";

globalThis.crypto ??= webcrypto;

const png = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a0BsAAAAASUVORK5CYII=", "base64");
const checksum = createHash("sha256").update(png).digest("hex");
const media = "medien/sample.png";

function campaignEvents(side, role, id, version) {
  const identity = { app: "agent-authority", seite: side, kampagne: id, version };
  const pointer = { ...identity, paket: `pakete/${id}/${version}/`, sha256: "e".repeat(64) };
  if (role !== "imported") pointer.veroeffentlichung = role === "active" ? 3 : 1;
  const project = {
    ...identity,
    format: 1,
    dauer_ms: 1000,
    wiederholen: false,
    medien: { [media]: { bytes: png.length, sha256: checksum } },
    ebenen: [{ typ: "bild", medium: media }, null, { typ: "text", text: `Fixture ${side}` }],
  };
  return [
    { kind: "campaign", role, id, pointer, project },
    { kind: "media", role, id, path: media, offset: 0, bytes: png.subarray(0, 20).toString("base64") },
    { kind: "media", role, id, path: media, offset: 20, bytes: png.subarray(20).toString("base64") },
  ];
}

function channelEvents(side) {
  return [
    { kind: "begin", enabled: side === "rechts", selection: `personal-${side}` },
    ...campaignEvents(side, "active", "published", "1.0.0"),
    ...campaignEvents(side, "previous", "published", "0.9.0"),
    ...campaignEvents(side, "imported", `personal-${side}`, "v1.0-rc_2"),
    { kind: "ready" },
  ].map(event => ({ schema: 1, side, ...event }));
}

function collect(side, events) {
  return collectLegacyShowbox(side, receive => events.forEach(receive));
}

test("keeps independent selected imports, publications, and media bytes", async () => {
  for (const side of ["links", "rechts"]) {
    const snapshot = await collect(side, channelEvents(side));
    assert.equal(snapshot.enabled, side === "rechts");
    assert.equal(snapshot.state.selection, `personal-${side}`);
    assert.equal(snapshot.state.active.pointer.veroeffentlichung, 3);
    assert.equal(snapshot.state.previous.pointer.veroeffentlichung, 1);
    const personal = snapshot.state.imported[`personal-${side}`];
    assert.equal(personal.pointer.veroeffentlichung, undefined);
    assert.equal(personal.project.wiederholen, false);
    for (const campaign of [snapshot.state.active, snapshot.state.previous, personal]) {
      assert.deepEqual(Buffer.from(campaign.files[media]), png);
    }
  }
});

test("rejects incomplete, wrong-side, and corrupt streams as a whole", async () => {
  await assert.rejects(collect("links", channelEvents("links").slice(0, -1)));
  await assert.rejects(collect("links", channelEvents("rechts")));
  const corrupt = channelEvents("links");
  corrupt.find(event => event.kind === "media").bytes = Buffer.alloc(20).toString("base64");
  await assert.rejects(collect("links", corrupt));

  const failed = channelEvents("links");
  failed[failed.length - 1] = { schema: 1, side: "links", kind: "failed" };
  await assert.rejects(collect("links", failed));
});

test("distinguishes a stage bundle, no saved campaign, and deferred delivery", async () => {
  const event = { schema: 1, side: "links" };
  assert.equal(await collect("links", [{ ...event, kind: "unavailable" }]), null);
  assert.deepEqual(await collect("links", [{ ...event, kind: "absent", enabled: false }]), {
    enabled: false, state: null,
  });
  const snapshot = await readLegacyShowbox("links", (command, args) => {
    assert.equal(command, "read_legacy_showbox");
    assert.equal(args.side, "links");
    setTimeout(() => channelEvents("links").forEach(args.channel.onmessage), 5);
    return Promise.resolve();
  }, class {});
  assert.equal(snapshot.state.selection, "personal-links");
});

test("falls back if the finished native read has no terminal event", async ({ mock }) => {
  mock.timers.enable({ apis: ["setTimeout"] });
  const pending = assert.rejects(
    readLegacyShowbox("links", async () => {}, class {}),
    /Missing legacy Showbox completion/,
  );
  await Promise.resolve();
  mock.timers.tick(10_000);
  await pending;
});
