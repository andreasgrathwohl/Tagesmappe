"""Prüft die Musterbelege mit Mustang, KoSIT-Validator und veraPDF; Exit 1 bei jeder Abweichung.

Mustang prüft PDF samt Anhang, veraPDF das PDF/A, KoSIT die XRechnungen. Was mit ``falsch`` beginnt, muss
durchfallen. Vorher laufen ``fetch_tools.py`` und ``make_samples.py``; nötig ist Java ab 11, in
``JAVA_HOME`` oder im Suchpfad.
Aufruf im Ordner ``server/``: ``uv run python tools/einvoice_check/check.py``
"""

import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

from fetch_tools import KOSIT, KOSIT_CONFIG, MUSTANG, VERAPDF

SAMPLES = Path(__file__).resolve().parents[2] / ".einvoice-check" / "samples"
REPORTS = SAMPLES.with_name("reports")
_KOSIT_REPORT = "{http://www.xoev.de/de/validator/varl/1}"


def _java() -> str:
    home = os.environ.get("JAVA_HOME")
    return str(Path(home) / "bin" / "java") if home else "java"


def run_java(*arguments: str | Path) -> tuple[int, str]:
    command = [_java(), "-Dfile.encoding=UTF-8", *map(str, arguments)]
    # Leere Pipe statt NUL: unter Windows bricht KoSIT sonst mit „Unzulässige Funktion“ ab
    result = subprocess.run(command, capture_output=True, input=b"", cwd=REPORTS)  # noqa: S603
    return result.returncode, (result.stdout + result.stderr).decode("utf-8", "replace")


def check_mustang(pdf: Path) -> tuple[bool, str]:
    exit_code, output = run_java(
        "-jar", MUSTANG, "--action", "validate", "--source", pdf, "--disable-file-logging", "--no-notices"
    )
    (REPORTS / f"{pdf.stem}-mustang.xml").write_text(output, "utf-8")
    # Mustang endet auch bei ungültigem PDF/A mit 0, deshalb zählt jede Zusammenfassung
    found = re.findall(r'<summary status="(\w+)"', output)
    if not found:
        raise SystemExit(f"Mustang liefert kein Ergebnis zu {pdf.name}:\n{output}")
    return exit_code == 0 and set(found) == {"valid"}, f"exit={exit_code} {found}"


def check_kosit(xmls: list[Path]) -> dict[Path, tuple[bool, str]]:
    _, output = run_java(
        "-jar", KOSIT, "-s", KOSIT_CONFIG / "scenarios.xml", "-r", KOSIT_CONFIG, "-o", REPORTS, *xmls
    )
    (REPORTS / "kosit.txt").write_text(output, "utf-8")
    results = {}
    for xml in xmls:
        report = ET.parse(REPORTS / f"{xml.stem}-report.xml").getroot()  # noqa: S314 – eigener Bericht
        assessment = report.find(f"{_KOSIT_REPORT}assessment")
        verdicts = [element.tag.removeprefix(_KOSIT_REPORT) for element in assessment]
        codes = [message.get("code") for message in report.iter(f"{_KOSIT_REPORT}message")]
        passed = verdicts == ["accept"] and report.get("valid") == "true"
        results[xml] = passed, f"{verdicts} {codes}"
    return results


def check_verapdf(pdf: Path) -> tuple[bool, str]:
    exit_code, output = run_java(
        "-cp", VERAPDF, "org.verapdf.apps.GreenfieldCliWrapper", "--flavour", "3b", "--format", "text", pdf
    )
    verdict = output.strip().partition(" ")[0]
    if verdict not in ("PASS", "FAIL"):
        raise SystemExit(f"veraPDF liefert kein Ergebnis zu {pdf.name}:\n{output}")
    return exit_code == 0 and verdict == "PASS", f"exit={exit_code} {verdict}"


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    shutil.rmtree(REPORTS, ignore_errors=True)
    REPORTS.mkdir()
    pdfs, xmls = sorted(SAMPLES.glob("*.pdf")), sorted(SAMPLES.glob("*.xml"))
    results = [("Mustang", pdf, *check_mustang(pdf)) for pdf in pdfs]
    results += [("KoSIT", xml, *result) for xml, result in check_kosit(xmls).items()]
    results += [("veraPDF", pdf, *check_verapdf(pdf)) for pdf in pdfs]

    unexpected = 0
    for tool, path, passed, detail in results:
        wrong = path.stem == "falsch"
        as_expected = passed != wrong
        unexpected += not as_expected
        verdict = "gültig" if passed else "ungültig"
        print(f"{'ok    ' if as_expected else 'FEHLER'} {tool:8}{path.name:32}{verdict:9} {detail}")
    # Ohne die falschen Dateien wäre nicht belegt, dass die Prüfer etwas finden
    if {path.name for path in (*pdfs, *xmls) if path.stem == "falsch"} != {"falsch.pdf", "falsch.xml"}:
        raise SystemExit("Die absichtlich falschen Dateien fehlen – make_samples.py ausführen")
    if unexpected:
        raise SystemExit(f"{unexpected} unerwartete Ergebnisse, Berichte in {REPORTS}")
    print("Alle Ergebnisse wie erwartet.")


if __name__ == "__main__":
    main()
