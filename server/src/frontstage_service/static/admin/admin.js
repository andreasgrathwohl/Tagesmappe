// Meldet, wenn eine htmx-Anfrage scheitert: htmx selbst lässt die Seite dann einfach unverändert stehen.
(() => {
  const show = (text) => {
    const box = document.getElementById("request-error");
    if (!box) return;
    box.textContent = text;
    box.hidden = !text;
  };
  document.addEventListener("htmx:beforeRequest", () => show(""));
  document.addEventListener("htmx:sendError", () =>
    show("Keine Verbindung zum Server. Prüf deine Verbindung und versuch es noch einmal."));
  document.addEventListener("htmx:responseError", (event) =>
    show(event.detail.xhr.status === 403
      ? "Deine Sitzung ist abgelaufen. Lade die Seite neu und melde dich an."
      : "Das hat nicht geklappt. Lade die Seite neu und versuch es noch einmal."));
})();
