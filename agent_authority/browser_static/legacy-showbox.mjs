import { validatePointer, validateProject } from "./showbox.mjs";

const APP = "agent-authority";
const ROLES = new Set(["active", "previous", "imported"]);
const TERMINAL = new Set(["ready", "absent", "unavailable", "failed"]);
const CHUNK_BYTES = 256 * 1024;
const MAX_BASE64_BYTES = 4 * Math.ceil(CHUNK_BYTES / 3);

function requireRecord(condition) {
  if (!condition) throw new Error("Invalid legacy Showbox data");
}

function validCampaignID(value) {
  return typeof value === "string" && /^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/.test(value);
}

function makeCampaign(event, side) {
  requireRecord(ROLES.has(event.role) && event.pointer?.kampagne === event.id);
  const { pointer } = event;
  if (event.role === "imported") {
    requireRecord(pointer.veroeffentlichung === undefined);
    // Imported packages have no server publication. The remaining fields use
    // the same identity and path rules as a published pointer.
    validatePointer({ ...pointer, veroeffentlichung: 1 }, APP, side);
  } else {
    validatePointer(pointer, APP, side);
  }
  const project = validateProject(event.project, pointer);
  const media = new Map(Object.entries(project.medien).map(([path, record]) => [path, {
    bytes: new Uint8Array(record.bytes), offset: 0,
  }]));
  return { role: event.role, id: event.id, pointer, project, media };
}

function receiveMedia(campaign, event) {
  requireRecord(campaign && campaign.role === event.role && campaign.id === event.id);
  const file = campaign.media.get(event.path);
  requireRecord(file && event.offset === file.offset && typeof event.bytes === "string"
    && event.bytes.length <= MAX_BASE64_BYTES);
  const chunk = atob(event.bytes);
  requireRecord(chunk.length > 0 && chunk.length <= CHUNK_BYTES
    && file.offset + chunk.length <= file.bytes.length);
  for (let index = 0; index < chunk.length; index += 1) {
    file.bytes[file.offset + index] = chunk.charCodeAt(index);
  }
  file.offset += chunk.length;
}

async function verifiedFiles(campaign) {
  const files = [];
  for (const [path, file] of campaign.media) {
    requireRecord(file.offset === file.bytes.length);
    const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", file.bytes));
    const checksum = Array.from(digest, value => value.toString(16).padStart(2, "0")).join("");
    requireRecord(checksum === campaign.project.medien[path].sha256);
    files.push([path, file.bytes.buffer]);
  }
  return Object.fromEntries(files);
}

export async function collectLegacyShowbox(side, receive) {
  requireRecord(side === "links" || side === "rechts");
  const campaigns = [];
  let settings;
  let terminal;
  let streamError;

  await receive(event => {
    if (streamError) return;
    try {
      requireRecord(!terminal && event?.schema === 1 && event.side === side);
      if (event.kind === "begin") {
        requireRecord(!settings && typeof event.enabled === "boolean"
          && (event.selection === null || validCampaignID(event.selection)));
        settings = { enabled: event.enabled, selection: event.selection };
      } else if (event.kind === "campaign") {
        requireRecord(settings);
        campaigns.push(makeCampaign(event, side));
      } else if (event.kind === "media") {
        receiveMedia(campaigns.at(-1), event);
      } else {
        requireRecord(TERMINAL.has(event.kind));
        terminal = event;
      }
    } catch (error) {
      streamError = error;
    }
  });

  if (streamError) throw streamError;
  requireRecord(terminal);
  if (terminal.kind === "unavailable") {
    requireRecord(!settings);
    return null;
  }
  if (terminal.kind === "absent") {
    requireRecord(!settings && typeof terminal.enabled === "boolean");
    return { enabled: terminal.enabled, state: null };
  }
  requireRecord(terminal.kind === "ready" && settings && campaigns.length > 0);

  const imported = Object.create(null);
  const state = { imported, selection: settings.selection };
  for (const campaign of campaigns) {
    const item = { pointer: campaign.pointer, project: campaign.project, files: await verifiedFiles(campaign) };
    if (campaign.role === "imported") {
      requireRecord(!Object.hasOwn(imported, campaign.id));
      imported[campaign.id] = item;
    } else {
      requireRecord(!Object.hasOwn(state, campaign.role));
      state[campaign.role] = item;
    }
  }
  return { enabled: settings.enabled, state };
}

export function readLegacyShowbox(side, invoke, Channel) {
  return collectLegacyShowbox(side, async receive => {
    const channel = new Channel();
    let timer;
    const complete = new Promise(resolve => {
      channel.onmessage = event => {
        receive(event);
        if (TERMINAL.has(event?.kind)) resolve();
      };
    });
    try {
      await invoke("read_legacy_showbox", { side, channel });
      const missingCompletion = new Promise((_, reject) => {
        // The native read has already finished. Only its final dispatched
        // event can still be in flight, so never hold up the tabs indefinitely.
        timer = setTimeout(() => reject(new Error("Missing legacy Showbox completion")), 10_000);
      });
      await Promise.race([complete, missingCompletion]);
    } finally {
      clearTimeout(timer);
      channel.onmessage = () => {};
    }
  });
}
