// Meldet, wenn eine htmx-Anfrage scheitert: htmx selbst lässt die Seite dann einfach unverändert stehen.
(() => {
  const show = (text) => {
    const box = document.getElementById("request-error");
    if (!box) return;
    box.textContent = text;
    box.hidden = !text;
    // Der Fokus holt die Meldung auch dann ins Bild, wenn weiter unten geklickt wurde
    if (text) box.focus();
  };
  document.addEventListener("htmx:beforeRequest", () => show(""));
  document.addEventListener("htmx:sendError", () =>
    show("Keine Verbindung zum Server. Prüf deine Verbindung und versuch es noch einmal."));
  document.addEventListener("htmx:responseError", (event) =>
    show(event.detail.xhr.getResponseHeader("X-Denied")
      ? "Das darf nur ein Inhaber. Geändert wurde nichts."
      : event.detail.xhr.status === 403
      ? "Deine Sitzung ist abgelaufen. Lade die Seite neu und melde dich an."
      : "Das hat nicht geklappt. Lade die Seite neu und versuch es noch einmal."));
})();

// Warnt, bevor eine getippte, nicht gespeicherte Notiz verloren geht.
(() => {
  const form = document.querySelector("form[data-guard]");
  if (!form) return;
  let changed = false;
  form.addEventListener("input", () => { changed = true; });
  form.addEventListener("submit", () => { changed = false; });
  window.addEventListener("beforeunload", (event) => { if (changed) event.preventDefault(); });
})();

// Kopiert einen angezeigten Link; ohne JavaScript bleibt der Knopf verborgen und man markiert ihn selbst.
(() => {
  const button = document.querySelector("button[data-copy]");
  if (!button || !navigator.clipboard) return;
  const status = document.getElementById("copy-status");
  button.hidden = false;
  button.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(document.getElementById(button.dataset.copy).textContent);
      status.textContent = "Kopiert.";
    } catch {
      status.textContent = "Das hat nicht geklappt. Markier den Link und kopier ihn selbst.";
    }
  });
})();
