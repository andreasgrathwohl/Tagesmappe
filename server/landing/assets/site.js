/*
 * Frontstage – Startseite: Bewegung und die kleinen Bedienstellen.
 * Ohne dieses Skript ist alles sichtbar und im Endzustand: Ausgangsstellungen gelten nur unter html.js.
 * Die Seite speichert nichts und sendet nichts.
 */
(function () {
  "use strict";
  var doc = document;
  var root = doc.documentElement;
  var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var hasIO = "IntersectionObserver" in window;

  function each(selector, fn, scope) {
    Array.prototype.forEach.call((scope || doc).querySelectorAll(selector), fn);
  }

  root.classList.add("js");

  function init() {
    header();
    reveals();
    faq();
    schoolNote();
  }

  /* Kopf: wird schmaler, die Kapsel „Jetzt“ zeigt die Uhrzeit der Station im Blick */
  function header() {
    var head = doc.querySelector(".site-header");
    var day = doc.getElementById("tag");
    var clock = doc.querySelector("[data-clock]");
    var ticking = false;

    function update() {
      ticking = false;
      head.classList.toggle("is-scrolled", window.scrollY > 24);
      if (!day) {
        return;
      }
      var rect = day.getBoundingClientRect();
      var mid = window.innerHeight * 0.5;
      var progress = (mid - rect.top) / rect.height;
      root.classList.toggle("in-day", progress > 0 && progress < 1);
      root.style.setProperty("--day", Math.max(0, Math.min(1, progress)).toFixed(4));
    }

    window.addEventListener(
      "scroll",
      function () {
        if (!ticking) {
          ticking = true;
          window.requestAnimationFrame(update);
        }
      },
      { passive: true }
    );
    window.addEventListener("resize", update);
    update();

    if (!hasIO || !clock) {
      return;
    }
    // Eine schmale Zone in Bildmitte: Die Station, die sie berührt, stellt die Uhr.
    var watcher = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (entry) {
          var time = entry.target.getAttribute("data-time");
          if (!entry.isIntersecting || clock.textContent === time) {
            return;
          }
          clock.textContent = time;
          clock.classList.remove("tick");
          void clock.offsetWidth; // Neustart der Animation
          clock.classList.add("tick");
        });
      },
      { rootMargin: "-50% 0px -50% 0px", threshold: 0 }
    );
    each("[data-time]", function (station) {
      watcher.observe(station);
    });
  }

  /* Stationen: bekommen .is-in, sobald sie ein Stück im Bild sind */
  function reveals() {
    var targets = doc.querySelectorAll("[data-reveal]");
    if (reduce || !hasIO) {
      each("[data-reveal]", function (el) {
        el.classList.add("is-in");
      });
      return;
    }
    var observer = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            entry.target.classList.add("is-in");
            observer.unobserve(entry.target);
          }
        });
      },
      // Schon ein sichtbarer Rand genügt (hohe Stationen erreichen keinen Anteil-Schwellwert);
      // der negative Rand unten wartet, bis die Station ein Stück im Bild ist.
      { threshold: 0, rootMargin: "0px 0px -18% 0px" }
    );
    Array.prototype.forEach.call(targets, function (el) {
      observer.observe(el);
    });
  }

  /* Fragen: details/summary gehen weich auf und zu (ohne Skript: sofort) */
  function faq() {
    if (reduce || !Element.prototype.animate) {
      return;
    }
    each(".faq details", function (details) {
      var summary = details.querySelector("summary");
      var running = null;

      summary.addEventListener("click", function (event) {
        event.preventDefault();
        var from = details.offsetHeight;
        var opening = !details.open || (running && details.classList.contains("is-closing"));
        if (running) {
          running.cancel();
        }
        details.classList.toggle("is-closing", !opening);
        if (opening) {
          details.open = true;
        }
        var to = opening ? details.scrollHeight : summary.offsetHeight;
        running = details.animate(
          { height: [from + "px", to + "px"] },
          { duration: 420, easing: "cubic-bezier(0.16, 1, 0.3, 1)" }
        );
        running.onfinish = function () {
          running = null;
          if (!opening) {
            details.open = false;
          }
          details.classList.remove("is-closing");
        };
      });
    });
  }

  /*
   * Hinweis für Schulen: kommt erst nach 30 Sekunden sichtbarer Seite und einer Bildschirmhöhe Scrollen, nimmt
   * keinen Fokus und bleibt nach dem Schließen weg, bis die Seite neu lädt. Gemerkt wird nichts.
   */
  function schoolNote() {
    var note = doc.querySelector("[data-school-note]");
    if (!note) {
      return;
    }
    var WAIT = 30000;
    var waited = 0;
    var since = 0;
    var timer = 0;
    var start = window.scrollY;
    var touched = false;
    var scrolled = false;
    var done = false;
    var before = null;
    var ticking = false;
    var quiet = [doc.getElementById("kollegium"), doc.getElementById("testen"), doc.querySelector(".site-footer")];

    /* Die Uhr läuft nur, solange die Seite zu sehen ist */
    function clock() {
      window.clearTimeout(timer);
      if (since) {
        waited += performance.now() - since;
        since = 0;
      }
      if (!doc.hidden && waited < WAIT) {
        since = performance.now();
        timer = window.setTimeout(function () {
          waited = WAIT;
          since = 0;
          update();
        }, WAIT - waited);
      }
    }

    function inView(el) {
      var rect = el && el.getBoundingClientRect();
      return Boolean(rect) && rect.bottom > 0 && rect.top < window.innerHeight;
    }

    /* Läge die Karte über dem, was gerade den Tastaturfokus hat? */
    function coversFocus() {
      var active = doc.activeElement;
      if (!active || note.contains(active) || !active.matches(":focus-visible")) {
        return false;
      }
      var rect = active.getBoundingClientRect();
      var own = note.getBoundingClientRect();
      var top = window.innerHeight - note.offsetHeight - 32;
      return rect.bottom > top && rect.top < window.innerHeight && rect.right > own.left && rect.left < own.right;
    }

    /* Hinter den Abschnitt in Bildmitte: So ist die Karte mit der Tabulatortaste das Nächste nach ihm */
    function place() {
      var mid = window.innerHeight / 2;
      each("main section", function (section) {
        var rect = section.getBoundingClientRect();
        if (rect.top <= mid && rect.bottom > mid && section.nextElementSibling !== note) {
          section.after(note);
        }
      });
    }

    function update() {
      ticking = false;
      if (done) {
        return;
      }
      if (!touched) {
        start = window.scrollY; // ein Sprung beim Laden (Anker, gemerkte Stelle) zählt nicht als Scrollen
      }
      scrolled = scrolled || Math.abs(window.scrollY - start) >= window.innerHeight;
      if (!scrolled || waited < WAIT) {
        return;
      }
      note.hidden = false; // ab jetzt messbar, aber noch unsichtbar
      var shown = note.classList.contains("is-shown");
      var show = !quiet.some(inView) && !coversFocus() && note.offsetHeight <= window.innerHeight / 4;
      if (show && !shown) {
        place();
        void note.offsetWidth; // Ausgangslage festhalten, damit der Übergang läuft
      }
      note.classList.toggle("is-shown", show);
    }

    function later() {
      if (!ticking && !done) {
        ticking = true;
        window.requestAnimationFrame(update);
      }
    }

    function close() {
      var inside = note.contains(doc.activeElement);
      done = true;
      window.clearTimeout(timer);
      note.classList.remove("is-shown");
      if (inside && before && before.isConnected) {
        before.focus({ preventScroll: true });
      }
    }

    note.addEventListener("focusin", function (event) {
      if (event.relatedTarget && !note.contains(event.relatedTarget)) {
        before = event.relatedTarget;
      }
    });
    note.querySelector("button").addEventListener("click", close);
    note.querySelector("a").addEventListener("click", function () {
      before = null; // der Fokus geht mit zum Abschnitt
      close();
    });
    doc.addEventListener("keydown", function (event) {
      if (event.key === "Escape" && note.classList.contains("is-shown")) {
        close();
      }
    });
    doc.addEventListener("visibilitychange", function () {
      if (!done) {
        clock();
      }
    });
    ["wheel", "touchstart", "pointerdown", "keydown"].forEach(function (type) {
      window.addEventListener(
        type,
        function () {
          touched = true;
        },
        { passive: true, once: true }
      );
    });
    doc.addEventListener("focusin", later);
    window.addEventListener("scroll", later, { passive: true });
    window.addEventListener("resize", later);
    clock();
  }

  if (doc.readyState === "loading") {
    doc.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
