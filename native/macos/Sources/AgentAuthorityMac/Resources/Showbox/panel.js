// Agent Authority Showbox panel: mounts the pinned Showbox module for one side. The native host only
// ever loads this page from its own scheme; the feed origin is fixed by the page's CSP.
import { mountShowbox } from "./showbox.mjs";

const query = new URLSearchParams(location.search);
const seite = query.get("seite");
const base = query.get("base");
if ((seite === "links" || seite === "rechts") && base) {
  mountShowbox(document.getElementById("host"), {
    app: "agent-authority", seite, baseUrl: base, locale: query.get("lang") === "en" ? "en" : "de",
  });
}
