#!/usr/bin/env python3
"""CloudKit-Schema der App aus den SwiftData-Modellen ableiten und mit dem bestehenden Schema zusammenführen.

Warum: Die App spiegelt ihre Daten über NSPersistentCloudKitContainer (ADR-0002). TestFlight-Builds sprechen nur die
Produktionsumgebung an, und dort legt CloudKit keine Typen von selbst an. Das Schema muss in die Entwicklungsumgebung
und von dort per „Deploy Schema Changes“ in die Produktion. Ohne Mac geht das über `xcrun cktool` auf dem
GitHub-Runner (Workflow `cloudkit-schema.yml`, docs/release/README.md Abschnitt 7).

Abbildung nach Apple, „Reading CloudKit Records for Core Data“:
- Record-Typ `CD_<Entität>`, Feld `CD_<Attribut>`, zusätzlich `CD_entityName` (STRING).
- Ganzzahl und Bool → INT64, Double → DOUBLE, Date → TIMESTAMP, UUID → STRING.
- String und Data (variable Länge) → STRING bzw. BYTES plus `CD_<Attribut>_ckAsset` (ASSET), weil Core Data große
  Werte selbst in ein Asset auslagert.
- Zu-eins-Beziehung → `CD_<Beziehung>` (STRING, recordName des Ziels). Die Zu-viele-Seite hat kein Feld.
- Viele-zu-viele (CDMR) kommt im Modell nicht vor; der Generator bricht dann ab, statt zu raten.

Zusammenführen ist nur additiv: Bestehende Typen, Felder, Optionen, Rollen und Rechte bleiben wörtlich erhalten;
es kommen nur fehlende Typen und Felder dazu. Ein Feld mit gleichem Namen, aber anderem Typ ist ein Fehler, denn
CloudKit kann den Typ eines Felds nicht ändern.

Aufrufe:
  python3 scripts/cloudkit_schema.py generate --output build/frontstage.ckdb
  python3 scripts/cloudkit_schema.py merge --current build/current.ckdb --output build/frontstage.ckdb \
      --report build/report.md
Nur Standardbibliothek, ab Python 3.9.
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_RECORDS_DIR = REPO_ROOT / "Frontstage" / "Data" / "Records"
DEFAULT_FACTORY_FILE = REPO_ROOT / "Frontstage" / "Data" / "ModelContainerFactory.swift"

# Swift-Typ → CloudKit-Feldtyp; True = variable Länge, bekommt ein `_ckAsset`-Feld.
SCALAR_TYPES: dict[str, tuple[str, bool]] = {
    "String": ("STRING", True),
    "Data": ("BYTES", True),
    "UUID": ("STRING", False),
    "URL": ("STRING", False),
    "Date": ("TIMESTAMP", False),
    "Int": ("INT64", False),
    "Int16": ("INT64", False),
    "Int32": ("INT64", False),
    "Int64": ("INT64", False),
    "Bool": ("INT64", False),
    "Double": ("DOUBLE", False),
    "Float": ("DOUBLE", False),
}


# Typen, die die App selbst schreibt, ohne SwiftData: das Gerätesignal (ADR-0027, `CloudDeviceSignal`).
APP_RECORD_FIELDS: dict[str, dict[str, str]] = {"DeviceSignal": {"sentAt": "TIMESTAMP"}}


class SchemaError(Exception):
    """Fehler, der den Lauf abbrechen muss: lieber kein Schema als ein falsches in der Produktion."""


# ---------------------------------------------------------------------------------------------------------------
# Swift-Modelle lesen


@dataclass
class ModelProperty:
    name: str
    swift_type: str  # ohne `?`, z. B. `String`, `[PlanWeekRecord]`
    inverse: str | None = None  # bei `@Relationship(inverse: \X.prop)`: `X.prop`


@dataclass
class ModelClass:
    name: str
    properties: list[ModelProperty] = field(default_factory=list)


_CLASS_RE = re.compile(r"^\s*(?:public\s+|internal\s+)?final\s+class\s+(\w+)\b.*\{\s*$")
_VAR_RE = re.compile(r"^\s*(?:(?:private|fileprivate|internal|public)(?:\(set\))?\s+)*var\s+(\w+)\s*:\s*([^={]+?)\s*(=.*)?$")
_INVERSE_RE = re.compile(r"inverse:\s*\\(\w+)\.(\w+)")


def _strip_comment(line: str) -> str:
    # Reicht für die Modelldateien: `//` kommt dort nicht in Zeichenketten vor.
    index = line.find("//")
    return line if index < 0 else line[:index]


def parse_models(records_dir: Path) -> list[ModelClass]:
    """Liest alle `@Model`-Klassen aus den Swift-Dateien eines Ordners."""
    models: list[ModelClass] = []
    for path in sorted(records_dir.glob("*.swift")):
        lines = path.read_text(encoding="utf-8").splitlines()
        index = 0
        while index < len(lines):
            if lines[index].strip() != "@Model":
                index += 1
                continue
            match = _CLASS_RE.match(lines[index + 1]) if index + 1 < len(lines) else None
            if not match:
                raise SchemaError(f"{path.name}: nach @Model folgt keine Klassendeklaration in einer Zeile.")
            model = ModelClass(match.group(1))
            index += 2
            pending: list[str] = []
            depth = 0
            while index < len(lines):
                raw = _strip_comment(lines[index])
                stripped = raw.strip()
                if depth == 0 and stripped == "}":
                    break
                if depth == 0 and stripped:
                    if stripped.startswith("@") and "var " not in stripped:
                        pending.append(stripped)
                    elif re.search(r"\bvar\s", stripped) and not re.search(r"\b(static|class|let)\s", stripped):
                        _add_property(model, path, stripped, pending)
                        pending = []
                    else:
                        pending = []
                depth += raw.count("{") - raw.count("}")
                index += 1
            models.append(model)
            index += 1
    if not models:
        raise SchemaError(f"Keine @Model-Klassen in {records_dir} gefunden.")
    return models


def _add_property(model: ModelClass, path: Path, line: str, attributes: list[str]) -> None:
    decorators = " ".join(attributes)
    # Attribute in derselben Zeile (`@Attribute(.externalStorage) var x: Data?`) abtrennen.
    while line.startswith("@"):
        end = _attribute_end(line)
        decorators += " " + line[:end]
        line = line[end:].strip()
    if "@Transient" in decorators:
        return
    match = _VAR_RE.match(line)
    if not match:
        raise SchemaError(f"{path.name}: Eigenschaft nicht lesbar: {line!r}")
    name, swift_type, initializer = match.group(1), match.group(2).strip(), match.group(3)
    if initializer is None and line.rstrip().endswith("{"):
        return  # berechnete Eigenschaft
    if "{" in swift_type:
        return
    swift_type = swift_type.rstrip("?").strip()
    inverse_match = _INVERSE_RE.search(decorators)
    inverse = f"{inverse_match.group(1)}.{inverse_match.group(2)}" if inverse_match else None
    model.properties.append(ModelProperty(name, swift_type, inverse))


def _attribute_end(line: str) -> int:
    """Ende eines führenden `@Name(...)` bzw. `@Name` in einer Zeile."""
    match = re.match(r"@\w+", line)
    assert match
    end = match.end()
    if end < len(line) and line[end] == "(":
        depth = 0
        for position in range(end, len(line)):
            if line[position] == "(":
                depth += 1
            elif line[position] == ")":
                depth -= 1
                if depth == 0:
                    return position + 1
        raise SchemaError(f"Klammer nicht geschlossen: {line!r}")
    return end


def parse_model_type_list(factory_file: Path) -> list[str]:
    """Namen aus `ModelContainerFactory.modelTypes`, damit kein Modell fehlt oder zu viel ist."""
    text = factory_file.read_text(encoding="utf-8")
    match = re.search(r"static var modelTypes[^{]*\{(.*?)\n  \}", text, re.S)
    if not match:
        raise SchemaError(f"`modelTypes` nicht gefunden in {factory_file}.")
    return re.findall(r"(\w+)\.self", match.group(1))


# ---------------------------------------------------------------------------------------------------------------
# Gewünschtes Schema


@dataclass
class FieldDef:
    name: str
    type: str
    options: str = ""  # z. B. `QUERYABLE SORTABLE`, nur bei übernommenen Feldern

    def render(self) -> str:
        return f"{self.name} {self.type}" + (f" {self.options}" if self.options else "")


@dataclass
class RecordType:
    name: str
    fields: list[FieldDef] = field(default_factory=list)
    grants: list[str] = field(default_factory=list)  # wörtlich, z. B. `GRANT READ TO "_world"`

    def field_names(self) -> set[str]:
        return {_unquote(item.name) for item in self.fields}


def desired_record_types(models: list[ModelClass]) -> list[RecordType]:
    """Leitet die CloudKit-Typen ab; prüft Beziehungen auf Gegenstücke."""
    by_name = {model.name: model for model in models}
    result: list[RecordType] = []
    for model in sorted(models, key=lambda item: item.name):
        record = RecordType(f"CD_{model.name}", [FieldDef("CD_entityName", "STRING")])
        for prop in model.properties:
            swift_type = prop.swift_type
            if swift_type.startswith("["):
                element = swift_type.strip("[]").rstrip("?").strip()
                if element not in by_name:
                    raise SchemaError(
                        f"{model.name}.{prop.name}: Sammlung `{swift_type}` wird nicht abgebildet "
                        "(nur Zu-viele-Beziehungen auf Modelle sind vorgesehen).")
                _check_to_many(model, prop, element, by_name)
                continue
            if swift_type in by_name:
                record.fields.append(FieldDef(f"CD_{prop.name}", "STRING"))
                continue
            if swift_type not in SCALAR_TYPES:
                raise SchemaError(
                    f"{model.name}.{prop.name}: Typ `{swift_type}` hat keine bekannte CloudKit-Abbildung. "
                    "Abbildung in scripts/cloudkit_schema.py ergänzen (mit Beleg), nicht raten.")
            ck_type, variable_length = SCALAR_TYPES[swift_type]
            record.fields.append(FieldDef(f"CD_{prop.name}", ck_type))
            if variable_length:
                record.fields.append(FieldDef(f"CD_{prop.name}_ckAsset", "ASSET"))
        record.fields = [record.fields[0]] + sorted(record.fields[1:], key=lambda item: item.name)
        result.append(record)
    return result


def _check_to_many(model: ModelClass, prop: ModelProperty, element: str, by_name: dict[str, ModelClass]) -> None:
    if not prop.inverse:
        raise SchemaError(f"{model.name}.{prop.name}: Zu-viele-Beziehung ohne `inverse:`; CloudKit braucht das Gegenstück.")
    target_type, target_prop = prop.inverse.split(".")
    if target_type != element:
        raise SchemaError(f"{model.name}.{prop.name}: inverse zeigt auf {target_type}, erwartet {element}.")
    counterpart = next((item for item in by_name[element].properties if item.name == target_prop), None)
    if counterpart is None:
        raise SchemaError(f"{model.name}.{prop.name}: Gegenstück {prop.inverse} fehlt.")
    if counterpart.swift_type != model.name:
        raise SchemaError(
            f"{model.name}.{prop.name}: Gegenstück {prop.inverse} ist `{counterpart.swift_type}`; "
            "Viele-zu-viele (CDMR) bildet der Generator nicht ab.")


# ---------------------------------------------------------------------------------------------------------------
# Bestehendes Schema (Ausgabe von `cktool export-schema`) lesen


@dataclass
class Schema:
    roles: list[str] = field(default_factory=list)  # wörtlich, z. B. `CREATE ROLE DeptManager`
    record_types: list[RecordType] = field(default_factory=list)

    def find(self, name: str) -> RecordType | None:
        return next((item for item in self.record_types if _unquote(item.name) == _unquote(name)), None)


def _unquote(name: str) -> str:
    return name[1:-1] if len(name) >= 2 and name[0] == name[-1] == '"' else name


def _strip_schema_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return "\n".join(re.split(r"//|--", line, maxsplit=1)[0] for line in text.splitlines())


def parse_schema(text: str) -> Schema:
    text = _strip_schema_comments(text)
    body = re.sub(r"^\s*DEFINE\s+SCHEMA\b", "", text.strip(), flags=re.I)
    schema = Schema()
    for statement in _split_top_level(body, ";"):
        statement = " ".join(statement.split())
        if not statement:
            continue
        if re.match(r"CREATE\s+ROLE\b", statement, re.I):
            schema.roles.append(statement)
            continue
        match = re.match(r'RECORD\s+TYPE\s+("[^"]+"|\w+)\s*\((.*)\)$', statement, re.I | re.S)
        if not match:
            raise SchemaError(f"Unbekannte Anweisung im bestehenden Schema: {statement[:80]!r}")
        record = RecordType(match.group(1))
        for item in _split_top_level(match.group(2), ","):
            item = item.strip()
            if not item:
                continue
            if re.match(r"GRANT\b", item, re.I):
                record.grants.append(item)
                continue
            parts = re.match(r'("[^"]+"|\w+)\s+(LIST\s*<\s*[^>]+>|ENCRYPTED\s+\w+|NUMBER\s+PREFERRED\s+AS\s+\w+|\w+)\s*(.*)$', item, re.I)
            if not parts:
                raise SchemaError(f"Feld nicht lesbar in {record.name}: {item!r}")
            record.fields.append(FieldDef(parts.group(1), " ".join(parts.group(2).split()), parts.group(3).strip()))
        schema.record_types.append(record)
    return schema


def _split_top_level(text: str, separator: str) -> list[str]:
    parts, depth, current, quoted = [], 0, [], False
    for char in text:
        if char == '"':
            quoted = not quoted
        elif not quoted and char in "(<":
            depth += 1
        elif not quoted and char in ")>":
            depth -= 1
        if char == separator and depth == 0 and not quoted:
            parts.append("".join(current))
            current = []
        else:
            current.append(char)
    parts.append("".join(current))
    return parts


# ---------------------------------------------------------------------------------------------------------------
# Zusammenführen und ausgeben


@dataclass
class MergeReport:
    added_types: list[str] = field(default_factory=list)
    added_fields: dict[str, list[str]] = field(default_factory=dict)
    unchanged_types: list[str] = field(default_factory=list)
    foreign_types: list[str] = field(default_factory=list)  # bestehen, gehören aber nicht zum Modell


def _type_compatible(existing: str, desired: str) -> bool:
    existing = existing.upper()
    if existing == desired:
        return True
    # Ein bei der Entwicklung implizit angelegtes NUMBER-Feld mit passender Vorgabe gilt als gleich.
    return existing == f"NUMBER PREFERRED AS {desired}"


def merge(current: Schema, desired: list[RecordType]) -> tuple[Schema, MergeReport]:
    report = MergeReport()
    merged = Schema(list(current.roles), [RecordType(item.name, list(item.fields), list(item.grants)) for item in current.record_types])
    desired_names = {item.name for item in desired}
    for record in merged.record_types:
        if _unquote(record.name) not in desired_names and _unquote(record.name).startswith("CD_"):
            report.foreign_types.append(_unquote(record.name))
    for wanted in desired:
        existing = merged.find(wanted.name)
        if existing is None:
            merged.record_types.append(RecordType(wanted.name, list(wanted.fields), list(wanted.grants)))
            report.added_types.append(wanted.name)
            continue
        present = {_unquote(item.name): item for item in existing.fields}
        added = []
        for item in wanted.fields:
            old = present.get(item.name)
            if old is None:
                existing.fields.append(item)
                added.append(item.name)
            elif not _type_compatible(old.type, item.type):
                raise SchemaError(
                    f"{wanted.name}.{item.name}: besteht als {old.type}, das Modell verlangt {item.type}. "
                    "CloudKit kann Feldtypen nicht ändern; Modell oder Abbildung prüfen.")
        if added:
            report.added_fields[wanted.name] = added
        else:
            report.unchanged_types.append(wanted.name)
    return merged, report


def render_schema(schema: Schema) -> str:
    lines = ["DEFINE SCHEMA", ""]
    for role in schema.roles:
        lines.append(f"    {role};")
    if schema.roles:
        lines.append("")
    for record in schema.record_types:
        items = [item.render() for item in record.fields] + record.grants
        lines.append(f"    RECORD TYPE {record.name} (")
        lines.extend(f"        {item}{',' if index < len(items) - 1 else ''}" for index, item in enumerate(items))
        lines.append("    );")
        lines.append("")
    return "\n".join(lines)


def render_report(report: MergeReport, desired: list[RecordType]) -> str:
    lines = ["## CloudKit-Schema: Abgleich mit dem Modell", ""]
    total = sum(len(item.fields) for item in desired)
    lines.append(f"Modell: {len(desired)} Record-Typen, {total} Felder.")
    lines.append("")
    if not report.added_types and not report.added_fields:
        lines.append("Nichts zu tun: Das bestehende Schema enthält bereits alle Typen und Felder des Modells.")
    if report.added_types:
        lines.append(f"Neue Record-Typen ({len(report.added_types)}): " + ", ".join(f"`{name}`" for name in report.added_types))
    for name, fields in report.added_fields.items():
        lines.append(f"Neue Felder in `{name}`: " + ", ".join(f"`{item}`" for item in fields))
    if report.unchanged_types:
        lines.append(f"Unverändert ({len(report.unchanged_types)}): " + ", ".join(f"`{name}`" for name in report.unchanged_types))
    if report.foreign_types:
        lines.append("")
        lines.append("Hinweis: Diese CD_-Typen bestehen, kommen im Modell aber nicht vor; sie bleiben erhalten: "
                     + ", ".join(f"`{name}`" for name in report.foreign_types))
    lines.append("")
    return "\n".join(lines)


def load_desired(records_dir: Path, factory_file: Path) -> list[RecordType]:
    models = parse_models(records_dir)
    listed = parse_model_type_list(factory_file)
    found = {model.name for model in models}
    missing, extra = sorted(set(listed) - found), sorted(found - set(listed))
    if missing or extra:
        raise SchemaError(
            "Modellliste und Record-Dateien passen nicht zusammen. "
            f"In modelTypes, aber ohne Datei: {missing or '-'}; mit Datei, aber nicht in modelTypes: {extra or '-'}.")
    return desired_record_types(models) + [
        RecordType(name, [FieldDef(key, value) for key, value in fields.items()])
        for name, fields in APP_RECORD_FIELDS.items()]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("command", choices=["generate", "merge"])
    parser.add_argument("--records", type=Path, default=DEFAULT_RECORDS_DIR)
    parser.add_argument("--factory", type=Path, default=DEFAULT_FACTORY_FILE)
    parser.add_argument("--current", type=Path, help="Ausgabe von `cktool export-schema` (nur bei merge)")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args(argv)
    try:
        desired = load_desired(args.records, args.factory)
        if args.command == "generate":
            schema, report = merge(Schema(), desired)
        else:
            if not args.current:
                raise SchemaError("merge braucht --current.")
            schema, report = merge(parse_schema(args.current.read_text(encoding="utf-8")), desired)
    except SchemaError as error:
        print(f"FEHLER: {error}", file=sys.stderr)
        return 1
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(render_schema(schema), encoding="utf-8")
    text = render_report(report, desired)
    if args.report:
        args.report.write_text(text, encoding="utf-8")
    print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
