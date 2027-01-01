"""Anleitung: gebaute Seiten passen zu den Quellen, sind in sich schlüssig und werden ausgeliefert."""

import importlib.util
import re
import sys
from pathlib import Path

SERVER = Path(__file__).resolve().parents[1]
GUIDE_DIR = SERVER / "landing" / "anleitung"

_spec = importlib.util.spec_from_file_location("build_guide", SERVER / "tools" / "build_guide.py")
build_guide = importlib.util.module_from_spec(_spec)
sys.modules[_spec.name] = build_guide  # dataclass sucht sein Modul dort
_spec.loader.exec_module(build_guide)


def _read(path: Path) -> str:
    # Zeilenenden angleichen: Git darf beim Auschecken unter Windows CRLF schreiben
    return path.read_text(encoding="utf-8").replace("\r\n", "\n")


def _pages() -> dict[str, str]:
    return {page.url: _read(GUIDE_DIR / page.slug / "index.html") for page in build_guide.PAGES}


def test_committed_pages_match_the_sources():
    # Wer guide/ ändert, baut neu: uv run python tools/build_guide.py
    for relative, content in build_guide.outputs().items():
        path = GUIDE_DIR / relative
        assert path.is_file(), f"{relative} fehlt – tools/build_guide.py ausführen"
        assert _read(path) == content, f"{relative} ist veraltet – tools/build_guide.py ausführen"
    built = {(GUIDE_DIR / relative).resolve() for relative in build_guide.outputs()}
    on_disk = {path.resolve() for path in GUIDE_DIR.rglob("*") if path.is_file()}
    assert on_disk == built, f"Dateien ohne Quelle: {on_disk - built}"


def test_assets_carry_the_current_version_mark():
    # Wer landing/assets/ ändert, baut neu (uv run python tools/build_guide.py): Ohne neue Marke liefert der
    # Zwischenspeicher vor dem Dienst noch Stunden die alte Stildatei zu den neuen Seiten aus.
    for relative, content in build_guide.stamped_pages().items():
        path = build_guide.LANDING / relative
        assert _read(path) == content, f"{relative}: Versionsmarke veraltet – tools/build_guide.py ausführen"
    pages = [path for path in build_guide.LANDING.rglob("*.html")]
    assert len(pages) >= len(build_guide.PAGES) + len(build_guide.STAMPED)
    for path in pages:
        refs = re.findall(r'"/assets/([\w./-]+\.(?:css|js|webp))([^"]*)"', _read(path))
        assert refs, f"{path.name}: bindet keine Stildatei ein"
        for name, suffix in refs:
            assert suffix == f"?v={build_guide.asset_version(name)}", f"{path}: {name} ohne aktuelle Marke"


def test_version_mark_follows_the_content_not_the_line_endings(tmp_path, monkeypatch):
    monkeypatch.setattr(build_guide, "ASSETS", tmp_path)
    (tmp_path / "a.css").write_bytes(b"p {\n  color: red;\n}\n")
    first = build_guide.asset_version("a.css")
    (tmp_path / "a.css").write_bytes(b"p {\r\n  color: red;\r\n}\r\n")
    assert build_guide.asset_version("a.css") == first
    (tmp_path / "a.css").write_bytes(b"p {\n  color: blue;\n}\n")
    assert build_guide.asset_version("a.css") != first
    stamped = build_guide.stamp_assets('<link href="/assets/a.css?v=0123456789"><img src="/assets/icon.svg">')
    assert (
        stamped
        == f'<link href="/assets/a.css?v={build_guide.asset_version("a.css")}"><img src="/assets/icon.svg">'
    )


def test_every_page_has_frame_and_links_all_topics():
    pages = _pages()
    for url, source in pages.items():
        assert source.count("<h1>") == 1, f"{url}: genau eine Hauptüberschrift"
        assert '<main id="inhalt"' in source and 'href="#inhalt"' in source, f"{url}: Sprunglink"
        topics = source[source.index('<nav class="guide-nav"') : source.index('<main id="inhalt"')]
        assert topics.count('aria-current="page"') == 1, f"{url}: eigener Eintrag in der Themenliste"
        # Der Verweis „Anleitung“ im Kopf ist nur auf der Übersicht die aktuelle Seite.
        head = source[source.index('<header class="site-header"') : source.index('<nav class="guide-nav"')]
        assert head.count('aria-current="page"') == (1 if url == "/anleitung/" else 0), f"{url}: Kopf"
        for other in pages:
            assert f'href="{other}"' in source, f"{url}: Verweis auf {other} fehlt"
        assert "{{" not in source, f"{url}: Platzhalter nicht ersetzt"


def test_internal_links_and_anchors_resolve():
    pages = _pages()
    for url, source in pages.items():
        ids = set(re.findall(r'\bid="([^"]+)"', source))
        for href in re.findall(r'href="([^"]+)"', source):
            if href.startswith("#"):
                assert href[1:] in ids, f"{url}: Sprungziel {href} fehlt"
            elif href.startswith("/anleitung/"):
                target, _, anchor = href.partition("#")
                assert target in pages, f"{url}: Seite {target} gibt es nicht"
                if anchor:
                    assert f'id="{anchor}"' in pages[target], f"{url}: Sprungziel {href} fehlt"


def test_figures_are_described_and_marked_as_examples():
    # Die Abbildungen sind Nachbauten mit erfundenen Daten: Jede ist beschrieben und trägt eine Unterschrift
    for url, source in _pages().items():
        figures = re.findall(r"<figure\b.*?</figure>", source, flags=re.S)
        if url != "/anleitung/":
            assert figures, f"{url}: keine Abbildung"
        for figure in figures:
            assert re.search(r'role="img" aria-label="[^"]{40,}"', figure), (
                f"{url}: Abbildung ohne Beschreibung"
            )
            assert "<figcaption>" in figure, f"{url}: Abbildung ohne Bildunterschrift"
    seating = _pages()["/anleitung/sitzplan/"]
    assert seating.count("Beispielansicht") >= 4
    assert "erfundenen Namen" in seating


def test_seating_page_covers_the_whole_path():
    text = re.sub(r"<[^>]+>", " ", _pages()["/anleitung/sitzplan/"])
    for phrase in (
        "Namen hinzufügen",
        "Neuer Sitzplan",
        "Erzeugen",
        "Aufbau",
        "Sitzregeln",
        "Als aktuellen Sitzplan nutzen",
        "Am Smartboard zeigen",
        "Drucken",
        "keine Noten",
    ):
        assert phrase in text, f"Sitzplan-Anleitung nennt „{phrase}“ nicht"


def test_guide_pages_are_served(client):
    for page in build_guide.PAGES:
        response = client.get(page.url)
        assert response.status_code == 200, page.url
        assert response.headers["content-type"].startswith("text/html")
        assert "unsafe-inline" not in response.headers["content-security-policy"]
        assert "set-cookie" not in response.headers
    redirect = client.get("/anleitung")
    assert redirect.status_code in (307, 308)
    assert redirect.headers["location"].endswith("/anleitung/")
    assert client.get("/anleitung/gibt-es-nicht/").status_code == 404
    assert client.get("/assets/guide.css").headers["content-type"].startswith("text/css")
    # Die Versionsmarke ändert nur die Adresse, nicht die Datei
    marked = client.get(f"/assets/guide.css?v={build_guide.asset_version('guide.css')}")
    assert marked.status_code == 200 and marked.headers["content-type"].startswith("text/css")
