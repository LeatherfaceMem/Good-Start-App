"""Build and verify the versioned, question-only Flutter SQLite catalog."""

import argparse
from contextlib import closing
from hashlib import sha256
import json
from pathlib import Path
import re
import sqlite3
from tempfile import TemporaryDirectory
from urllib.parse import urlsplit


CATALOG = Path("catalog/v1")
IMAGE_PREFIX = "assets/catalog/v1/images/"
GROUP_COUNTS = (147, 82, 59, 181, 136, 95, 127, 53, 119, 51)
FIRST_AID_SOURCE = "f78ba265c35920e99f6f8c830ac41c82ffb696437e7f2a3f260a956b86d56c0d"
BANKS = {"official": "official_review", "psychological": "psychological_review"}
# Fingerprints of the ordered prompts, options, printed keys, and image
# associations checked against the validated PDF and provider snapshots.
AUDITED_MAPPINGS = {
    "official": "5c48a39ea796178d3969be5a07531b87c5dd7f1a3cb6733ea3aadda1a5debeed",
    "psychological": "2f445544ac99a90f5fac20ad61622e451b506908f3fff5082ae7faeed127e173",
}
PUBLIC_HOSTS = {"roadpolice.am", "bibip.am", "varord.am", "www.varord.am"}
QUESTION_FIELDS = {
    "id", "group", "language", "number", "sourceGroup", "source", "sourcePage",
    "sourceDocumentSha256", "sourceOrder", "sourceProvider", "section", "topic",
    "verified", "prompt", "options", "key", "image", "imageSha256",
    "verificationReference", "origin", "contentVersion", "alternateSources",
}
ALTERNATE_FIELDS = {"id", "sourceOrder", "source", "sourceProvider"}
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
PNG_CHUNKS = {b"IHDR", b"PLTE", b"IDAT", b"IEND", b"tRNS", b"cHRM",
              b"gAMA", b"sRGB", b"iCCP", b"sBIT", b"pHYs"}
SCHEMA = """
CREATE TABLE edition (
    kind TEXT PRIMARY KEY,
    version TEXT NOT NULL UNIQUE,
    source TEXT NOT NULL
) WITHOUT ROWID;
CREATE TABLE question (
    kind TEXT NOT NULL REFERENCES edition(kind),
    position INTEGER NOT NULL,
    record TEXT NOT NULL,
    PRIMARY KEY (kind, position)
) WITHOUT ROWID;
PRAGMA user_version = 1;
"""


def require(condition, message):
    if not condition:
        raise ValueError(message)


def public_url(value):
    uri = urlsplit(value)
    return uri.scheme == "https" and uri.netloc in PUBLIC_HOSTS and not uri.fragment


def image_bytes(path):
    """Keep encoded pixels and color profiles, stripping textual and camera metadata."""
    data = path.read_bytes()
    if path.suffix == ".png":
        require(data.startswith(PNG_MAGIC), f"Malformed PNG: {path.name}")
        clean = bytearray(PNG_MAGIC)
        offset = len(PNG_MAGIC)
        while offset + 12 <= len(data):
            size = int.from_bytes(data[offset:offset + 4], "big")
            chunk = data[offset + 4:offset + 8]
            end = offset + size + 12
            require(end <= len(data), f"Invalid PNG chunk: {path.name}")
            if chunk in PNG_CHUNKS:
                clean.extend(data[offset:end])
            if chunk == b"IEND":
                return bytes(clean)
            offset = end
    elif path.suffix == ".jpg":
        require(data.startswith(b"\xff\xd8") and data.endswith(b"\xff\xd9"),
                f"Malformed JPEG: {path.name}")
        clean = bytearray(data[:2])
        offset = 2
        while offset + 4 <= len(data) and data[offset] == 0xff:
            start = offset
            while offset < len(data) and data[offset] == 0xff:
                offset += 1
            marker = data[offset]
            if marker == 0xda:
                return bytes(clean) + data[start:]
            size = int.from_bytes(data[offset + 1:offset + 3], "big")
            end = offset + 1 + size
            require(size >= 2 and end <= len(data), f"Invalid JPEG segment: {path.name}")
            payload = data[offset + 3:end]
            keep_app = ((marker == 0xe0 and payload[:5] == b"JFIF\0"
                         and payload[12:14] == b"\0\0")
                        or (marker == 0xe2 and payload.startswith(b"ICC_PROFILE\0"))
                        or (marker == 0xee and payload.startswith(b"Adobe")))
            if keep_app or (not 0xe0 <= marker <= 0xef and marker != 0xfe):
                clean.extend(data[start:end])
            offset = end
    raise ValueError(f"Incomplete or unsupported image: {path.name}")


def build(assets):
    destination = assets / CATALOG
    require(not (destination / "questions.sqlite").exists(),
            f"Catalog already exists: {destination}. Use a fresh output location for regeneration.")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=destination.parent) as temporary:
        staged = Path(temporary)
        (staged / "images").mkdir()
        with closing(sqlite3.connect(staged / "questions.sqlite")) as db, db:
            db.executescript(SCHEMA)
            images = {}
            for kind, directory in BANKS.items():
                bank = json.loads((assets / directory / "bank.json").read_text(encoding="utf-8"))
                db.execute("INSERT INTO edition VALUES (?, ?, ?)",
                           (kind, bank["version"], bank["source"]))
                for index, row in enumerate(bank["questions"], 1):
                    record = {key: value for key, value in row.items() if key in QUESTION_FIELDS}
                    if "alternateSources" in record:
                        record["alternateSources"] = [
                            {key: value for key, value in item.items() if key in ALTERNATE_FIELDS}
                            for item in record["alternateSources"]
                        ]
                    if row.get("image"):
                        name = Path(row["image"]).name
                        require(row["image"] == f"assets/{directory}/{name}",
                                f"Invalid source image path: {row['id']}")
                        if name not in images:
                            source = assets / directory / name
                            if kind == "psychological":
                                require(sha256(source.read_bytes()).hexdigest() == row["imageSha256"],
                                        f"Original image checksum mismatch: {row['id']}")
                            payload = image_bytes(source)
                            (staged / "images" / name).write_bytes(payload)
                            images[name] = sha256(payload).hexdigest()
                        record["image"] = IMAGE_PREFIX + name
                        record["imageSha256"] = images[name]
                    db.execute("INSERT INTO question VALUES (?, ?, ?)",
                               (kind, index, json.dumps(record, ensure_ascii=False, separators=(",", ":"))))
        verify(staged)
        staged.rename(destination)


def verify(catalog):
    database = (catalog / "questions.sqlite").resolve()
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        require(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)],
                "Catalog failed SQLite integrity check")
        require(db.execute("PRAGMA foreign_key_check").fetchall() == [],
                "Catalog has orphaned questions")
        require(db.execute("PRAGMA user_version").fetchone() == (1,), "Unsupported catalog schema")
        require(db.execute("SELECT type, name FROM sqlite_master ORDER BY name").fetchall() ==
                [("table", "edition"), ("table", "question"), ("index", "sqlite_autoindex_edition_2")],
                "Unexpected schema objects in the question-only catalog")
        for table, columns in (("edition", ["kind", "version", "source"]),
                               ("question", ["kind", "position", "record"])):
            require([column[1] for column in db.execute(f"PRAGMA table_info({table})")] == columns,
                    f"Unexpected columns in {table}")
        editions = {kind: (version, source) for kind, version, source in
                    db.execute("SELECT kind, version, source FROM edition")}
        require(editions.keys() == BANKS.keys(), "Expected official and psychological editions")
        seen = set()
        hashes = {}
        for kind, (version, source) in editions.items():
            require(bool(version) and public_url(source), f"Invalid edition: {kind}")
            entries = db.execute("SELECT position, record FROM question WHERE kind = ? ORDER BY position",
                                 (kind,)).fetchall()
            count = sum(GROUP_COUNTS) if kind == "official" else 77
            require([position for position, _ in entries] == list(range(1, count + 1)),
                    f"Expected {count} ordered {kind} questions")
            rows = [json.loads(record) for _, record in entries]
            mappings = [
                [row["id"], row["prompt"], row["options"], row["key"], row.get("image")]
                for row in rows
            ]
            encoded = json.dumps(mappings, ensure_ascii=False, separators=(",", ":")).encode()
            require(sha256(encoded).hexdigest() == AUDITED_MAPPINGS[kind],
                    f"{kind}: prompts, answers, or image associations differ from the audited edition")
            images = set()
            for row in rows:
                identity, options, key = row["id"], row["options"], row["key"]
                require(row.keys() <= QUESTION_FIELDS and identity not in seen
                        and row["language"] == "hy" and row["group"] == "ABC"
                        and row["contentVersion"] == version and public_url(row["source"])
                        and bool(row["prompt"].strip()) and bool(row["verificationReference"])
                        and isinstance(options, list) and len(options) >= 2
                        and all(option.strip() for option in options)
                        and type(key) is int and 0 <= key < len(options),
                        f"{kind}: invalid question or key for {identity}")
                seen.add(identity)
                for alternative in row.get("alternateSources", []):
                    require(alternative.keys() <= ALTERNATE_FIELDS and public_url(alternative["source"]),
                            f"Invalid alternate source: {identity}")
                image = row.get("image")
                if kind == "psychological":
                    require(row["section"] == "psychological" and row["verified"] is True and image,
                            f"Unverified psychological question or missing image: {identity}")
                if image:
                    name = image.removeprefix(IMAGE_PREFIX)
                    pattern = r"diagram-[0-9a-f]{64}\.png" if kind == "official" else r"[0-9a-f]{64}\.(png|jpg)"
                    require(image == IMAGE_PREFIX + name and re.fullmatch(pattern, name),
                            f"Unexpected image path: {identity}")
                    if name not in hashes:
                        path = catalog / "images" / name
                        payload = path.read_bytes()
                        require(payload == image_bytes(path), f"Unexpected image metadata: {name}")
                        hashes[name] = sha256(payload).hexdigest()
                    require(hashes[name] == row["imageSha256"], f"Image checksum mismatch: {name}")
                    images.add(name)
            if kind == "official":
                expected = [(g, n) for g, size in enumerate(GROUP_COUNTS, 1)
                            for n in range(1, size + 1)]
                require([(row["sourceGroup"], row["number"]) for row in rows] == expected,
                        "Official group counts or order differ")
                require(all(row["origin"] == "official-review"
                            and urlsplit(row["source"]).path == f"/exam/abc/hy/{row['sourceGroup']}.pdf"
                            for row in rows), "Unexpected official question provenance")
                require(sum(bool(row.get("image")) for row in rows) == 715 and len(images) == 706,
                        "Expected 715 illustrated questions using 706 diagrams")
                group_ten = [row for row in rows if row["sourceGroup"] == 10]
                require(all(row["sourceDocumentSha256"] == FIRST_AID_SOURCE for row in group_ten)
                        and sum(row["number"] not in (33, 34) for row in group_ten) == 49,
                        "Expected 49 verified first-aid questions from the audited Group 10")
            else:
                require(len(images) == 77, "Expected 77 distinct psychological images")
        require({path.name for path in (catalog / "images").iterdir()} == hashes.keys(),
                "Catalog image directory contains unreferenced files")
        require({path.name for path in catalog.iterdir()} == {"questions.sqlite", "images"},
                "Unexpected files beside the catalog")
    print("Verified 1,050 A/B/C questions (49 first aid), 77 psychological questions, and 783 images.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("build", "verify"))
    parser.add_argument("--assets", type=Path, default=Path("assets"))
    args = parser.parse_args()
    try:
        if args.action == "build":
            build(args.assets)
        else:
            verify(args.assets / CATALOG)
    except (OSError, ValueError, IndexError, TypeError, KeyError, sqlite3.Error) as error:
        parser.exit(1, f"Question catalog: {error}\n")


if __name__ == "__main__":
    main()
