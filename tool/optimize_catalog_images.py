"""Build a verified lossless catalog from an existing production catalog."""

import argparse
from contextlib import closing
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
from shutil import copyfile
import sqlite3

from PIL import Image

from review_assets import IMAGE_PREFIX, require, verify


def optimize(source, output, candidates):
    verify(source, required_languages=("ru", "en"))
    output.mkdir(parents=True)
    (output / "images").mkdir()
    replacements = {}
    before = after = 0
    for original in sorted((source / "images").iterdir()):
        payload = original.read_bytes()
        before += len(payload)
        target = original.name
        if original.name.startswith("diagram-") and original.suffix == ".png":
            webp_name = original.with_suffix(".webp").name
            with Image.open(BytesIO(payload)) as image:
                profile = image.info.get("icc_profile")
                if not (image.info.keys() - {"icc_profile"}):
                    if candidates is None:
                        encoded = BytesIO()
                        image.save(encoded, "WEBP", lossless=True, method=6,
                                   quality=100, exact=True, icc_profile=profile)
                        candidate = encoded.getvalue()
                    else:
                        cached = candidates / webp_name
                        candidate = cached.read_bytes() if cached.is_file() else payload
                    if len(candidate) < len(payload):
                        with Image.open(BytesIO(candidate)) as decoded:
                            require(decoded.format == "WEBP" and decoded.size == image.size
                                    and decoded.info.get("icc_profile") == profile
                                    and decoded.convert("RGBA").tobytes() == image.convert("RGBA").tobytes(),
                                    f"Lossless comparison failed: {original.name}")
                        payload, target = candidate, webp_name
                        replacements[IMAGE_PREFIX + original.name] = (
                            IMAGE_PREFIX + target, sha256(payload).hexdigest(),
                        )
        (output / "images" / target).write_bytes(payload)
        after += len(payload)

    database = output / "questions.sqlite"
    copyfile(source / database.name, database)

    def update_image(record):
        replacement = replacements.get(record.get("image"))
        if replacement is None:
            return False
        record["image"], record["imageSha256"] = replacement
        return True

    def encode(record):
        return json.dumps(record, ensure_ascii=False, separators=(",", ":"))

    with closing(sqlite3.connect(database)) as db:
        with db:
            for kind, position, raw in db.execute("SELECT kind, position, record FROM question").fetchall():
                record = json.loads(raw)
                if update_image(record):
                    db.execute("UPDATE question SET record = ? WHERE kind = ? AND position = ?",
                               (encode(record), kind, position))
            for identity, language, raw in db.execute(
                "SELECT canonical_identity, language, record FROM question_translation"
            ).fetchall():
                record = json.loads(raw)
                if update_image(record["question"]):
                    db.execute("UPDATE question_translation SET record = ? WHERE canonical_identity = ? AND language = ?",
                               (encode(record), identity, language))
        # Larger SQLite pages reduce overflow pages for the catalog's JSON rows.
        db.execute("PRAGMA page_size = 16384")
        db.execute("VACUUM")

    verify(output, required_languages=("ru", "en"))
    print(f"{len(replacements)} optimized diagrams; image bytes: {before:,} to {after:,}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--candidates", type=Path, help="Validate preferred WebP files from an earlier encoding run")
    args = parser.parse_args()
    optimize(args.source, args.output, args.candidates)


if __name__ == "__main__":
    main()
