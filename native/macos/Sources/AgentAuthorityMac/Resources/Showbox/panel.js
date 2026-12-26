// Agent Authority Showbox panel: mounts the pinned Showbox module for one side. The native host only
// ever loads this page from its own scheme; the feed origin is fixed by the page's CSP.
import { mountShowbox } from "./showbox.mjs";
import { mountFamilyShowbox } from "./showbox-family.mjs";

const query = new URLSearchParams(location.search);
const seite = query.get("seite");
const base = query.get("base");
if ((seite === "links" || seite === "rechts") && base) {
  const locale = query.get("lang") === "en" ? "en" : "de";
  // The page is its own WebView: it cannot see the app's controls, and its CSP allows no other origin.
  mountFamilyShowbox(document.getElementById("host"), {
    app: "agent-authority", side: seite, locale, baseUrl: base, pointing: false, weather: false,
    helpUrl: "hilfe-agent-authority.json",
    mountProgram: (container, programOpen) =>
      mountShowbox(container, { app: "agent-authority", seite, baseUrl: base, locale, canSync: programOpen }),
  });
}
