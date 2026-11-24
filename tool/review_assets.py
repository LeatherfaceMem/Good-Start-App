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
OFFICIAL_DIAGRAM = r"diagram-[0-9a-f]{64}\.(?:png|webp)"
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
    elif path.suffix == ".webp":
        require(data[:4] == b"RIFF" and data[8:12] == b"WEBP"
                and int.from_bytes(data[4:8], "little") == len(data) - 8,
                f"Malformed WebP: {path.name}")
        offset = 12
        chunks = []
        while offset + 8 <= len(data):
            chunk = data[offset:offset + 4]
            size = int.from_bytes(data[offset + 4:offset + 8], "little")
            end = offset + 8 + size + size % 2
            require(end <= len(data) and chunk in {b"VP8X", b"ICCP", b"VP8L"},
                    f"Unexpected WebP chunk: {path.name}")
            if chunk == b"VP8L":
                require(size >= 5 and data[offset + 8] == 0x2F,
                        f"Invalid lossless WebP header: {path.name}")
            chunks.append(chunk)
            offset = end
        require(offset == len(data) and chunks.count(b"VP8L") == 1
                and len(chunks) == len(set(chunks)), f"Invalid lossless WebP: {path.name}")
        return data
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


def audited_image(path):
    if path is not None and path.endswith(".webp"):
        # The digest-based stem identifies the same audited source diagram.
        return path.removesuffix(".webp") + ".png"
    return path


def verify(catalog, *, required_languages=(), image_directory=None):
    image_dir = image_directory or catalog / "images"
    database = (catalog / "questions.sqlite").resolve()
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        require(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)],
                "Catalog failed SQLite integrity check")
        require(db.execute("PRAGMA foreign_key_check").fetchall() == [],
                "Catalog has orphaned questions")
        require(db.execute("PRAGMA user_version").fetchone() == (1,), "Unsupported catalog schema")
        objects = set(db.execute("SELECT type, name FROM sqlite_master"))
        base = {("table", "edition"), ("table", "question"), ("index", "sqlite_autoindex_edition_2")}
        translation_table = ("table", "question_translation")
        require(objects in (base, base | {translation_table}),
                "Unexpected schema objects in the question-only catalog")
        for table, columns in (("edition", ["kind", "version", "source"]),
                               ("question", ["kind", "position", "record"])):
            require([column[1] for column in db.execute(f"PRAGMA table_info({table})")] == columns,
                    f"Unexpected columns in {table}")
        editions = {kind: (version, source) for kind, version, source in
                    db.execute("SELECT kind, version, source FROM edition")}
        require(editions.keys() == BANKS.keys(), "Expected official and psychological editions")
        seen = set()
        canonical = {}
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
                [row["id"], row["prompt"], row["options"], row["key"], audited_image(row.get("image"))]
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
                canonical[f"{row['language']}:{identity}"] = row
                for alternative in row.get("alternateSources", []):
                    require(alternative.keys() <= ALTERNATE_FIELDS and public_url(alternative["source"]),
                            f"Invalid alternate source: {identity}")
                image = row.get("image")
                if kind == "psychological":
                    require(row["section"] == "psychological" and row["verified"] is True and image,
                            f"Unverified psychological question or missing image: {identity}")
                if image:
                    name = image.removeprefix(IMAGE_PREFIX)
                    pattern = OFFICIAL_DIAGRAM if kind == "official" else r"[0-9a-f]{64}\.(png|jpg)"
                    require(image == IMAGE_PREFIX + name and re.fullmatch(pattern, name),
                            f"Unexpected image path: {identity}")
                    if name not in hashes:
                        path = image_dir / name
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
        translated = {}
        if translation_table in objects:
            translated = verify_translations(db, image_dir, canonical, hashes)
        for language in required_languages:
            require(translated.get(language) == {"official": 1050, "firstAid": 49, "psychological": 77},
                    f"Production coverage is incomplete: {language}")
        require({path.name for path in image_dir.iterdir()} == hashes.keys(),
                "Catalog image directory contains unreferenced files")
        expected_files = {"questions.sqlite"} if image_directory else {"questions.sqlite", "images"}
        require({path.name for path in catalog.iterdir()} == expected_files,
                "Unexpected files beside the catalog")
    print("Verified 1,050 A/B/C questions (49 first aid), 77 psychological questions, and 783 images.")


def verify_translations(db, image_dir, canonical, hashes):
    columns = db.execute("PRAGMA table_info(question_translation)").fetchall()
    require([(col[1], col[5]) for col in columns] ==
            [("canonical_identity", 1), ("language", 2), ("record", 0)],
            "Unexpected translation schema")
    coverage = {}
    for identity, language, raw in db.execute(
        "SELECT canonical_identity, language, record FROM question_translation"
    ):
        original = canonical.get(identity)
        require(original is not None and language in {"ru", "en"}, f"Invalid translation identity: {identity}")
        record = json.loads(raw)
        require(set(record) == {"canonicalIdentity", "canonicalPrompt", "canonicalOptions", "question", "optionOrder"}
                and record["canonicalIdentity"] == identity and record["canonicalPrompt"] == original["prompt"]
                and record["canonicalOptions"] == original["options"], f"Translation source differs: {identity}")
        row = record["question"]
        order = record["optionOrder"]
        count = len(original["options"])
        key = row["key"]
        require(row.keys() <= QUESTION_FIELDS and row["id"] == original["id"]
                and row["group"] == original["group"] and row["language"] == language
                and row["verified"] is True and row["verificationReference"].strip()
                and row["prompt"].strip() and all(option.strip() for option in row["options"])
                and len(row["options"]) == count
                and type(key) is int and 0 <= key < count
                and isinstance(order, list) and all(type(index) is int for index in order)
                and sorted(order) == list(range(count)) and order[key] == original["key"],
                f"Invalid translated question or answer mapping: {identity}:{language}")
        counts = coverage.setdefault(language, {"official": 0, "firstAid": 0, "psychological": 0})
        source = row["source"]
        require(public_url(source), f"Invalid translated source: {identity}:{language}")
        if original["origin"] == "official-review":
            group = original["sourceGroup"]
            require(str(row["sourceGroup"]) == str(group) and row["number"] == original["number"]
                    and urlsplit(source).path == f"/exam/abc/{language}/{group}.pdf",
                    f"Invalid translated A/B/C source: {identity}:{language}")
            counts["official"] += 1
            first_aid = group == 10 and original["number"] not in (33, 34)
            if first_aid:
                require(row.get("section") == "firstAid", f"Unclassified first-aid translation: {identity}")
                counts["firstAid"] += 1
            else:
                require(row.get("section") == original.get("section"), f"Category changed: {identity}")
        else:
            require(row["section"] == "psychological" and row["source"] == original["source"]
                    and order == list(range(count)) and row.get("image") == original.get("image"),
                    f"Psychological practice provenance or answer order changed: {identity}:{language}")
            counts["psychological"] += 1
        image = row.get("image")
        require(bool(image) == bool(original.get("image")), f"Missing or extra translated diagram: {identity}:{language}")
        if image:
            name = image.removeprefix(IMAGE_PREFIX)
            pattern = OFFICIAL_DIAGRAM if original["origin"] == "official-review" else r"[0-9a-f]{64}\.(png|jpg)"
            require(image == IMAGE_PREFIX + name and re.fullmatch(pattern, name),
                    f"Invalid translated diagram path: {identity}:{language}")
            if name not in hashes:
                path = image_dir / name
                payload = path.read_bytes()
                require(payload == image_bytes(path), f"Unexpected translated diagram metadata: {name}")
                hashes[name] = sha256(payload).hexdigest()
            require(hashes[name] == row["imageSha256"], f"Translated diagram checksum mismatch: {name}")
    print("Verified translated display records:", coverage)
    return coverage


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("build", "verify"))
    parser.add_argument("--assets", type=Path, default=Path("assets"))
    parser.add_argument("--require-localizations", action="store_true")
    args = parser.parse_args()
    try:
        if args.action == "build":
            build(args.assets)
        else:
            verify(args.assets / CATALOG, required_languages=("ru", "en") if args.require_localizations else ())
    except (OSError, ValueError, IndexError, TypeError, KeyError, sqlite3.Error) as error:
        parser.exit(1, f"Question catalog: {error}\n")


if __name__ == "__main__":
    main()
