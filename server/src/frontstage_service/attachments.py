"""Bilddateien der Rückmeldungen im Dateisystem.

Erst in ``.staging`` schreiben, nach dem COMMIT per Umbenennen veröffentlichen: So entsteht
weder ein Datensatz ohne Bilder noch ein Bilderordner ohne Datensatz. Mit Schlüssel liegen die Dateien
schon im ``.staging``-Ordner verschlüsselt; entschlüsselt wird nur im Speicher (``read``).
"""

import os
import shutil
from collections.abc import Iterator
from pathlib import Path
from typing import Literal
from uuid import UUID

from .crypto import MAGIC, ContentCipher, DecryptionError, attachment_context

_STAGING = ".staging"


class AttachmentStore:
    def __init__(self, root: Path, cipher: ContentCipher | None = None) -> None:
        self._root = root
        self._cipher = cipher

    def _staging_dir(self, feedback_id: UUID) -> Path:
        return self._root / _STAGING / str(feedback_id)

    def _final_dir(self, feedback_id: UUID) -> Path:
        return self._root / str(feedback_id)

    def save(self, feedback_id: UUID, position: int, data: bytes, extension: Literal["png", "jpg"]) -> Path:
        if extension not in ("png", "jpg"):
            raise ValueError("Nur png und jpg sind erlaubt.")
        folder = self._staging_dir(feedback_id)
        folder.mkdir(parents=True, exist_ok=True)
        target = folder / f"{int(position)}.{extension}"
        if self._cipher is not None:
            data = self._cipher.encrypt(data, attachment_context(feedback_id, int(position)))
        target.write_bytes(data)
        return target

    def publish(self, feedback_id: UUID) -> None:
        staging = self._staging_dir(feedback_id)
        if not staging.is_dir():
            return
        staging.rename(self._final_dir(feedback_id))

    def discard(self, feedback_id: UUID) -> None:
        shutil.rmtree(self._staging_dir(feedback_id), ignore_errors=True)

    def paths(self, feedback_id: UUID) -> list[Path]:
        folder = self._final_dir(feedback_id)
        if not folder.is_dir():
            return []
        return sorted((p for p in folder.iterdir() if p.stem.isdigit()), key=lambda p: int(p.stem))

    def path(self, feedback_id: UUID, position: int) -> Path | None:
        for candidate in self.paths(feedback_id):
            if int(candidate.stem) == position:
                return candidate
        return None

    def open_file(self, feedback_id: UUID, position: int, path: Path) -> bytes:
        """Inhalt der Datei im Klartext, nur im Speicher."""
        data = path.read_bytes()
        if not data.startswith(MAGIC):
            return data
        context = attachment_context(feedback_id, position)
        if self._cipher is None:
            raise DecryptionError(f"Kein Schlüssel für das verschlüsselte Bild ({context}).")
        return self._cipher.decrypt(data, context)

    def read(self, feedback_id: UUID, position: int) -> tuple[bytes, str] | None:
        """Bild und Dateiendung eines veröffentlichten Anhangs."""
        path = self.path(feedback_id, position)
        if path is None:
            return None
        return self.open_file(feedback_id, position, path), path.suffix

    def _all_folders(self) -> Iterator[tuple[UUID, Path]]:
        """Veröffentlichte Ordner und die in ``.staging``."""
        yield from self._ids_in(self._root)
        yield from self._ids_in(self._root / _STAGING)

    def _all_files(self) -> Iterator[tuple[UUID, int, Path]]:
        for feedback_id, folder in self._all_folders():
            for path in folder.iterdir():
                if path.stem.isdigit():
                    yield feedback_id, int(path.stem), path

    def sealed_files(self) -> Iterator[tuple[UUID, int, Path]]:
        for feedback_id, position, path in self._all_files():
            with path.open("rb") as file:
                if file.read(len(MAGIC)) == MAGIC:
                    yield feedback_id, position, path

    def seal_existing(self) -> int:
        """Verschlüsselt alle Klartextdateien, jede atomar; gibt ihre Anzahl zurück."""
        if self._cipher is None:
            return 0
        # Reste eines Abbruchs: Sie heißen nie wie ein Bild (``0.png.tmp``)
        for _, folder in self._all_folders():
            for leftover in folder.glob("*.tmp"):
                leftover.unlink()
        count = 0
        for feedback_id, position, path in list(self._all_files()):
            data = path.read_bytes()
            if data.startswith(MAGIC):
                continue
            temporary = path.with_name(f"{path.name}.tmp")
            with temporary.open("wb") as file:
                file.write(self._cipher.encrypt(data, attachment_context(feedback_id, position)))
                file.flush()
                os.fsync(file.fileno())
            os.replace(temporary, path)
            count += 1
        return count

    def delete_all(self, feedback_id: UUID) -> None:
        shutil.rmtree(self._final_dir(feedback_id), ignore_errors=True)
        self.discard(feedback_id)

    def _ids_in(self, folder: Path) -> list[tuple[UUID, Path]]:
        """Unterordner mit Rückmeldungs-Kennung als Namen; alles andere bleibt unberührt."""
        if not folder.is_dir():
            return []
        found: list[tuple[UUID, Path]] = []
        for entry in folder.iterdir():
            if not entry.is_dir():
                continue
            try:
                found.append((UUID(entry.name), entry))
            except ValueError:
                continue
        return found

    def stale_staging_ids(self, older_than: float) -> list[UUID]:
        """Staging-Ordner, die seit ``older_than`` (Unix-Zeit) unverändert sind: Reste eines Absturzes."""
        return [fid for fid, path in self._ids_in(self._root / _STAGING) if path.stat().st_mtime < older_than]

    def published_ids(self) -> list[UUID]:
        return [fid for fid, _ in self._ids_in(self._root)]
