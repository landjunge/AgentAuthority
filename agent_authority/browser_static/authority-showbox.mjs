import { mountShowbox } from "./showbox.mjs";

const baseUrl = "https://v2202608211799501333.goodsrv.de/showbox/v1/";

function preferenceKey(accountId, side) {
  return `agent-authority.showbox.${JSON.stringify([accountId, side])}`;
}

function legacyRestoredKey(accountId, side) {
  return `agent-authority.showbox.legacy.${JSON.stringify([accountId, side])}`;
}

function accountStorage(accountId, side) {
  const key = JSON.stringify([accountId, side]);
  let connection;
  function database() {
    connection ??= new Promise((resolve, reject) => {
      const opening = indexedDB.open("AgentAuthorityShowbox-v1", 1);
      opening.onupgradeneeded = () => opening.result.createObjectStore("channels");
      opening.onsuccess = () => {
        opening.result.onversionchange = () => opening.result.close();
        resolve(opening.result);
      };
      opening.onerror = () => reject(opening.error);
    }).catch(error => {
      connection = undefined;
      throw error;
    });
    return connection;
  }

  async function access(update) {
    const db = await database();
    return new Promise((resolve, reject) => {
      const transaction = db.transaction("channels", update ? "readwrite" : "readonly");
      const store = transaction.objectStore("channels");
      const request = store.get(key);
      let value;
      let error;
      request.onsuccess = () => {
        const previous = request.result;
        value = previous ?? {};
        if (!update) return;
        try {
          value = update(value, previous !== undefined);
          if (value !== previous) store.put(value, key);
        } catch (failure) {
          error = failure;
          transaction.abort();
        }
      };
      transaction.oncomplete = () => resolve(value);
      transaction.onabort = () => reject(error ?? transaction.error);
    });
  }

  return {
    read: () => access(),
    accept: campaign => access(state => {
      const previous = state.active;
      if (previous?.pointer.veroeffentlichung >= campaign.pointer.veroeffentlichung) return state;
      return { ...state, active: campaign, previous };
    }),
    select: id => access(state => ({ ...state, selection: id })),
    saveImported: campaign => access(state => {
      const id = campaign.pointer.kampagne;
      if (state.active?.pointer.kampagne === id) throw new Error("Campaign ID is in use");
      return { ...state, imported: { ...state.imported, [id]: campaign }, selection: id };
    }),
    restoreLegacy: snapshot => access((state, exists) => exists ? state : snapshot),
    close: () => connection?.then(db => db.close()).catch(() => {}),
  };
}

export function legacyShowboxRestored(accountId, side) {
  try { return localStorage.getItem(legacyRestoredKey(accountId, side)) === "true"; }
  catch (_) { return false; }
}

export async function restoreAuthorityShowbox(accountId, side, snapshot) {
  if (!snapshot) return;
  if (snapshot.state) {
    const storage = accountStorage(accountId, side);
    try { await storage.restoreLegacy(snapshot.state); }
    finally { storage.close(); }
  }
  const key = preferenceKey(accountId, side);
  if (localStorage.getItem(key) === null) localStorage.setItem(key, String(snapshot.enabled));
  localStorage.setItem(legacyRestoredKey(accountId, side), "true");
}

function mountChannel(accountId, side, language, signal) {
  const id = `showbox-${side}`;
  const tablist = document.querySelector(`[data-showbox-tabs=${side}]`);
  const tabs = Array.from(tablist.querySelectorAll("button"));
  const panels = tabs.map(tab => document.getElementById(tab.getAttribute("aria-controls")));
  const toggle = document.querySelector(`[data-showbox-toggle=${side}]`);
  const options = document.querySelector(`[data-showbox-options=${side}]`);
  const error = document.querySelector(`[data-showbox-error=${side}]`);
  const select = document.getElementById(`${id}-campaign`);
  const importInput = document.getElementById(`${id}-import`);
  const preference = preferenceKey(accountId, side);
  let selected = 0;
  let explicit = null;
  let player;

  function displayTabs(enabled) {
    tablist.hidden = !enabled;
    for (const [index, panel] of panels.entries()) {
      const active = selected === index;
      panel.hidden = !active;
      tabs[index].tabIndex = active ? 0 : -1;
      tabs[index].setAttribute("aria-selected", String(active));
      if (enabled) {
        panel.setAttribute("role", "tabpanel");
        panel.setAttribute("aria-labelledby", tabs[index].id);
      } else {
        panel.removeAttribute("role");
        panel.removeAttribute("aria-labelledby");
      }
    }
  }

  function displayCampaigns() {
    if (!player) return;
    const automatic = select.options[0];
    const campaigns = player.listCampaigns();
    const previous = select.value;
    if (select.options.length !== campaigns.length + 1 ||
        campaigns.some(({ kampagne, version }, index) =>
          select.options[index + 1]?.label !== `${kampagne} · ${version}`)) {
      select.replaceChildren(automatic, ...campaigns.map(({ kampagne, version }) =>
        new Option(`${kampagne} · ${version}`, kampagne)));
    }
    const value = explicit ?? "";
    if (previous !== value || select.value !== value) select.value = value;
  }

  function update() {
    if (!toggle.checked) selected = 0;
    displayTabs(toggle.checked);
    options.hidden = !toggle.checked;
    if (!toggle.checked) {
      player?.destroy();
      player = undefined;
      explicit = null;
      select.replaceChildren(select.options[0]);
      select.value = "";
      importInput.value = "";
      error.hidden = true;
    } else if (!player) {
      player = mountShowbox(panels[1], {
        app: "agent-authority", seite: side, baseUrl,
        locale: language, storage: accountStorage(accountId, side),
        onStatus({ selection }) {
          explicit = selection;
          queueMicrotask(displayCampaigns);
        },
      });
    }
  }

  function readEnabled() {
    try { return localStorage.getItem(preference) !== "false"; }
    catch { return true; }
  }

  async function changeCampaign(change) {
    const active = player;
    error.hidden = true;
    if (!active) return;
    try {
      await change(active);
    } catch {
      if (player === active) {
        error.hidden = false;
        displayCampaigns();
      }
    }
  }

  toggle.checked = readEnabled();
  toggle.addEventListener("change", () => {
    try { localStorage.setItem(preference, String(toggle.checked)); } catch {}
    update();
  }, { signal });
  window.addEventListener("storage", event => {
    if (event.key === preference) {
      toggle.checked = readEnabled();
      update();
    }
  }, { signal });
  tabs.forEach((tab, index) => {
    tab.addEventListener("click", () => {
      selected = index;
      displayTabs(toggle.checked);
    }, { signal });
    tab.addEventListener("keydown", event => {
      if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return;
      event.preventDefault();
      selected = event.key === "Home" ? 0 : event.key === "End" ? 1 : 1 - index;
      displayTabs(toggle.checked);
      tabs[selected].focus();
    }, { signal });
  });
  select.addEventListener("change", () => {
    const value = select.value || null;
    changeCampaign(active => active.selectCampaign(value));
  }, { signal });
  importInput.addEventListener("change", () => {
    const file = importInput.files[0];
    if (file) changeCampaign(active => active.importCampaign(file));
    importInput.value = "";
  }, { signal });
  update();

  return {
    setLocale(locale) {
      language = locale;
      player?.setLocale(locale);
    },
    destroy() {
      selected = 0;
      toggle.checked = false;
      update();
    },
  };
}

export function mountAuthorityShowboxes({ accountId, locale }) {
  const scope = new AbortController();
  const settings = document.getElementById("showbox-settings");
  const channels = ["links", "rechts"].map(side =>
    mountChannel(accountId, side, locale, scope.signal));
  settings.hidden = false;
  return {
    setLocale(next) {
      for (const channel of channels) channel.setLocale(next);
    },
    destroy() {
      scope.abort();
      for (const channel of channels) channel.destroy();
      settings.hidden = true;
    },
  };
}
