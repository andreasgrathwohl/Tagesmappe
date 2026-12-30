"""Tests für scripts/cloudkit_schema.py. Aufruf: `python -m unittest scripts/test_cloudkit_schema.py`."""

from __future__ import annotations

import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import cloudkit_schema as ck  # noqa: E402

EXPORTED = textwrap.dedent('''\
    DEFINE SCHEMA

        RECORD TYPE CD_NoteRecord (
            "___createTime" TIMESTAMP,
            "___recordID"   REFERENCE QUERYABLE,
            CD_entityName   STRING,
            CD_title        STRING QUERYABLE SEARCHABLE,
            CD_count        NUMBER PREFERRED AS INT64,
            GRANT WRITE TO "_creator",
            GRANT READ TO "_world"
        );

        RECORD TYPE Users (
            "___createTime" TIMESTAMP,
            roles           LIST<INT64>,
            GRANT WRITE TO "_creator",
            GRANT READ TO "_world"
        );
    ''')


def _write_models(folder: Path, files: dict[str, str], listed: list[str]) -> tuple[Path, Path]:
    records = folder / "Records"
    records.mkdir()
    for name, body in files.items():
        (records / f"{name}.swift").write_text(textwrap.dedent(body), encoding="utf-8")
    factory = folder / "ModelContainerFactory.swift"
    names = ", ".join(f"{item}.self" for item in listed)
    factory.write_text(f"enum F {{\n  static var modelTypes: [any PersistentModel.Type] {{\n    [{names}]\n  }}\n}}\n",
                       encoding="utf-8")
    return records, factory


NOTE = '''\
    import SwiftData

    /// Eine Notiz.
    @Model
    final class NoteRecord {
      var id: UUID = UUID()
      var title: String = ""  // Titel
      var count: Int = 0
      var isDone: Bool = false
      var weight: Double = 0
      var createdAt: Date = Date.now
      @Attribute(.externalStorage) var drawing: Data?
      var folder: FolderRecord?
      init(title: String = "") {
        self.title = title
        var unused = 1
      }
    }

    extension NoteRecord {
      var label: String { title }
    }
    '''

FOLDER = '''\
    import SwiftData

    @Model
    final class FolderRecord {
      var name: String = ""
      @Relationship(deleteRule: .cascade, inverse: \\NoteRecord.folder)
      var notes: [NoteRecord]? = []
      init() {}
    }
    '''


class GenerateTests(unittest.TestCase):
    def desired(self, files: dict[str, str], listed: list[str]) -> list[ck.RecordType]:
        with tempfile.TemporaryDirectory() as tmp:
            records, factory = _write_models(Path(tmp), files, listed)
            return ck.load_desired(records, factory)

    def test_maps_attribute_types_and_relationships(self) -> None:
        desired = {item.name: item for item in self.desired({"NoteRecord": NOTE, "FolderRecord": FOLDER},
                                                             ["NoteRecord", "FolderRecord"])}
        note = {item.name: item.type for item in desired["CD_NoteRecord"].fields}
        self.assertEqual(note, {
            "CD_entityName": "STRING", "CD_id": "STRING", "CD_title": "STRING", "CD_title_ckAsset": "ASSET",
            "CD_count": "INT64", "CD_isDone": "INT64", "CD_weight": "DOUBLE", "CD_createdAt": "TIMESTAMP",
            "CD_drawing": "BYTES", "CD_drawing_ckAsset": "ASSET", "CD_folder": "STRING",
        })
        folder = {item.name for item in desired["CD_FolderRecord"].fields}
        self.assertEqual(folder, {"CD_entityName", "CD_name", "CD_name_ckAsset"})  # Zu-viele-Seite ohne Feld

    def test_entity_name_comes_first(self) -> None:
        desired = self.desired({"NoteRecord": NOTE, "FolderRecord": FOLDER}, ["NoteRecord", "FolderRecord"])
        models = [item for item in desired if item.name.startswith("CD_")]
        self.assertTrue(models and all(item.fields[0].name == "CD_entityName" for item in models))

    def test_unknown_type_fails(self) -> None:
        body = NOTE.replace("var weight: Double = 0", "var place: CGPoint = .zero")
        with self.assertRaisesRegex(ck.SchemaError, "CGPoint"):
            self.desired({"NoteRecord": body, "FolderRecord": FOLDER}, ["NoteRecord", "FolderRecord"])

    def test_many_to_many_fails(self) -> None:
        note = NOTE.replace(
            "var folder: FolderRecord?",
            "@Relationship(inverse: \\FolderRecord.notes) var folder: [FolderRecord]? = []")
        with self.assertRaisesRegex(ck.SchemaError, "Viele-zu-viele"):
            self.desired({"NoteRecord": note, "FolderRecord": FOLDER}, ["NoteRecord", "FolderRecord"])

    def test_model_list_must_match_files(self) -> None:
        with self.assertRaisesRegex(ck.SchemaError, "FolderRecord"):
            self.desired({"NoteRecord": NOTE, "FolderRecord": FOLDER}, ["NoteRecord"])

    def test_real_models_generate(self) -> None:
        desired = ck.load_desired(ck.DEFAULT_RECORDS_DIR, ck.DEFAULT_FACTORY_FILE)
        names = {item.name for item in desired}
        models = {f"CD_{name}" for name in ck.parse_model_type_list(ck.DEFAULT_FACTORY_FILE)}
        self.assertEqual(names, models | {"DeviceSignal"})
        self.assertIn("CD_StudentRecord", names)
        plan_week = {item.name for item in next(i for i in desired if i.name == "CD_PlanWeekRecord").fields}
        self.assertIn("CD_coursePlan", plan_week)


class MergeTests(unittest.TestCase):
    def test_parses_exported_schema(self) -> None:
        schema = ck.parse_schema(EXPORTED)
        self.assertEqual([item.name for item in schema.record_types], ["CD_NoteRecord", "Users"])
        note = schema.record_types[0]
        self.assertIn('"___recordID"', [item.name for item in note.fields])
        self.assertEqual(note.grants, ['GRANT WRITE TO "_creator"', 'GRANT READ TO "_world"'])
        users = schema.record_types[1]
        self.assertEqual(users.fields[-1].type, "LIST<INT64>")

    def test_merge_is_additive_and_keeps_existing(self) -> None:
        current = ck.parse_schema(EXPORTED)
        desired = [
            ck.RecordType("CD_NoteRecord", [ck.FieldDef("CD_entityName", "STRING"), ck.FieldDef("CD_title", "STRING"),
                                            ck.FieldDef("CD_count", "INT64"), ck.FieldDef("CD_body", "STRING")]),
            ck.RecordType("CD_TagRecord", [ck.FieldDef("CD_entityName", "STRING")]),
        ]
        merged, report = ck.merge(current, desired)
        self.assertEqual(report.added_types, ["CD_TagRecord"])
        self.assertEqual(report.added_fields, {"CD_NoteRecord": ["CD_body"]})
        text = ck.render_schema(merged)
        self.assertIn("CD_title STRING QUERYABLE SEARCHABLE", text)
        self.assertIn("RECORD TYPE Users", text)
        self.assertIn("roles LIST<INT64>", text)
        self.assertIn('GRANT READ TO "_world"', text)
        # Was ausgegeben wird, muss sich wieder lesen lassen und dasselbe ergeben.
        again = ck.parse_schema(text)
        self.assertEqual(ck.render_schema(again), text)

    def test_type_conflict_fails(self) -> None:
        current = ck.parse_schema(EXPORTED)
        desired = [ck.RecordType("CD_NoteRecord", [ck.FieldDef("CD_title", "INT64")])]
        with self.assertRaisesRegex(ck.SchemaError, "CD_title"):
            ck.merge(current, desired)

    def test_nothing_to_do_is_reported(self) -> None:
        current = ck.parse_schema(EXPORTED)
        desired = [ck.RecordType("CD_NoteRecord", [ck.FieldDef("CD_title", "STRING")])]
        _, report = ck.merge(current, desired)
        self.assertIn("Nichts zu tun", ck.render_report(report, desired))

    def test_comments_are_ignored(self) -> None:
        schema = ck.parse_schema("DEFINE SCHEMA\n// Kommentar\nRECORD TYPE A ( -- Notiz\n x STRING /* b */ );\n")
        self.assertEqual([item.name for item in schema.record_types[0].fields], ["x"])


if __name__ == "__main__":
    unittest.main()
