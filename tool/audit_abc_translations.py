"""Reconcile staged official A/B/C translations against the bundled Armenian catalog."""

import argparse
from collections import Counter, defaultdict
from contextlib import closing
from hashlib import sha256
import json
from pathlib import Path
import re
import sqlite3

import fitz
from PIL import Image

from stage_bank import ANSWER


def normalize(text):
    return " ".join(text.split())


def diagram_fingerprint(path):
    with Image.open(path) as image:
        rgb = image.convert("RGB")
        return rgb.size, sha256(rgb.tobytes()).hexdigest()


def page_diagrams(page, expected_numbers):
    words = page.get_text("words")
    headings = [(int(word[4][:-1]), word[1]) for word in words
                if 38 <= word[0] <= 48 and re.fullmatch(r"\d+[.)]", word[4])]
    assert [number for number, _ in headings] == expected_numbers, page.number + 1
    bounds = [top for _, top in headings[1:]] + [page.rect.height - 32]
    images = page.get_image_info(hashes=True)
    result = {}
    for (number, top), bottom in zip(headings, bounds, strict=True):
        signatures = []
        for image in images:
            left, y0, right, y1 = image["bbox"]
            if top <= y0 and y1 <= bottom:
                overlay = tuple(word[4] for word in words
                                if left <= word[0] < right and y0 <= word[1] < y1)
                signatures.append((image["digest"].hex(), overlay))
        result[number] = signatures
    return result


def armenian_diagrams(path, original):
    assert {row["sourceDocumentSha256"] for row in original.values()} == {sha256(path.read_bytes()).hexdigest()}
    rows_by_page = defaultdict(list)
    for number, row in original.items():
        rows_by_page[row["sourcePage"]].append(number)
    result = {}
    with fitz.open(path) as pdf:
        for number, page in enumerate(pdf, 1):
            result.update(page_diagrams(page, rows_by_page[number]))
    return result


def audit_source(root, source, original):
    language, group = source["language"], source["group"]
    pdf = root / source["file"]
    review_dir = root / "staged" / f"{language}-{group}"
    staged = json.loads((review_dir / "review.json").read_text(encoding="utf-8"))
    report = staged["report"]
    assert source["sha256"] == sha256(pdf.read_bytes()).hexdigest(), pdf
    staged_rows = staged["questions"]
    numbers = [row["number"] for row in staged_rows]
    assert staged["source"] == source["url"], pdf
    assert numbers == list(range(1, report["declared"] + 1)), pdf
    missing = sorted(set(original) - set(numbers))
    extra = sorted(set(numbers) - set(original))
    by_page = defaultdict(list)
    issues = {}
    diagram_differences = []
    for row in staged_rows:
        number = row["number"]
        assert row["sourceDocumentSha256"] == source["sha256"], (pdf, number)
        assert row["sourceGroup"] == group and row["language"] == language, (pdf, number)
        by_page[row["sourcePage"]].append(row)
        reasons = list(row["extractionIssues"])
        if any("\ufffd" in text for text in [row["prompt"], *row["options"]]):
            reasons.append("Replacement character in extracted text")
        if number in original:
            canonical = original[number]
            if len(row["options"]) != len(canonical["options"]):
                reasons.append("Option count differs from Armenian")
            if row["key"] != canonical["key"]:
                reasons.append("Printed answer position differs from Armenian")
            if bool(row["image"]) != bool(canonical.get("image")):
                reasons.append("Diagram presence differs from Armenian")
            elif row["image"] and diagram_fingerprint(review_dir / row["image"]) != diagram_fingerprint(
                Path(canonical["image"])
            ):
                diagram_differences.append(number)
        if reasons:
            issues[number] = reasons

    key_checks = 0
    text_mismatches = []
    key_mismatch_pages = []
    source_diagram_differences = []
    reference_diagrams = armenian_diagrams(root.parent / f"abc-hy-{group}.pdf", original)
    with fitz.open(pdf) as document:
        for index, page in enumerate(document, 1):
            rows = by_page[index]
            current_diagrams = page_diagrams(page, [row["number"] for row in rows])
            for row in rows:
                number = row["number"]
                assert bool(current_diagrams[number]) == bool(row["image"]), (pdf, number)
                if current_diagrams[number] != reference_diagrams.get(number):
                    source_diagram_differences.append(number)
            printed = []
            blocks = []
            lines = []
            for line in page.get_text(sort=True).splitlines():
                if match := ANSWER.fullmatch(line.strip()):
                    printed.append(int(match[1]) - 1)
                    blocks.append(normalize(" ".join(lines)))
                    lines.clear()
                else:
                    lines.append(line)
            if printed == [row["key"] for row in rows]:
                key_checks += len(printed)
            else:
                key_mismatch_pages.append(index)
            for row, block in zip(rows, blocks):
                expected = normalize(" ".join([
                    f"{row['number']}. {row['prompt']}",
                    *(f"{n}. {option}" for n, option in enumerate(row["options"], 1)),
                ]))
                if not block.endswith(expected):
                    text_mismatches.append(row["number"])

    return {
        **source,
        "declared": report["declared"],
        "extracted": len(staged_rows),
        "independentlyCheckedKeys": key_checks,
        "diagramCrops": report["diagrams"],
        "missingCanonicalNumbers": missing,
        "extraSourceNumbers": extra,
        "documentIssues": report["documentIssues"],
        "questionIssues": issues,
        "keyMismatchPages": key_mismatch_pages,
        "textCrosscheckFlags": text_mismatches,
        "diagramPixelDifferences": diagram_differences,
        "sourceDiagramDifferences": source_diagram_differences,
        "validation": "source-staged; semantic answer alignment and visual review pending",
    }


def write_review_database(root, output, reports, original):
    if output.resolve().is_relative_to(Path("assets").resolve()):
        raise ValueError("Keep unreviewed translations outside app assets")
    output.parent.mkdir(parents=True, exist_ok=True)
    with closing(sqlite3.connect(output)) as db, db:
        db.execute("PRAGMA foreign_keys = ON")
        db.execute("""CREATE TABLE IF NOT EXISTS translation_source (
            language TEXT NOT NULL, source_group INTEGER NOT NULL, provenance TEXT NOT NULL,
            PRIMARY KEY (language, source_group)
        ) WITHOUT ROWID""")
        db.execute("""CREATE TABLE IF NOT EXISTS translation_candidate (
            canonical_identity TEXT NOT NULL, language TEXT NOT NULL,
            source_group INTEGER NOT NULL, source_number INTEGER NOT NULL,
            source_page INTEGER NOT NULL, record TEXT NOT NULL,
            PRIMARY KEY (canonical_identity, language),
            UNIQUE (language, source_group, source_number),
            FOREIGN KEY (language, source_group) REFERENCES translation_source
        ) WITHOUT ROWID""")
        db.execute("DELETE FROM translation_candidate")
        db.execute("DELETE FROM translation_source")
        for report in reports:
            language, group = report["language"], report["group"]
            db.execute("INSERT INTO translation_source VALUES (?, ?, ?)", (
                language, group, json.dumps(report, ensure_ascii=False),
            ))
            stage = root / "staged" / f"{language}-{group}"
            data = json.loads((stage / "review.json").read_text(encoding="utf-8"))
            for row in data["questions"]:
                number = row["number"]
                canonical = original[group][number]
                db.execute("INSERT INTO translation_candidate VALUES (?, ?, ?, ?, ?, ?)", (
                    f"hy:{canonical['id']}", language, group, number, row["sourcePage"],
                    json.dumps(row, ensure_ascii=False),
                ))
        print("Staged candidate rows:", dict(db.execute(
            "SELECT language, count(*) FROM translation_candidate GROUP BY language"
        )))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("review_directory", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--review-database", type=Path, help="Optional local, question-only review database")
    args = parser.parse_args()
    sources = json.loads((args.review_directory / "sources.json").read_text(encoding="utf-8-sig"))
    pairs = Counter((source["language"], source["group"]) for source in sources)
    assert pairs == Counter((lang, group) for lang in ("ru", "en") for group in range(1, 11))
    original = defaultdict(dict)
    with closing(sqlite3.connect("file:assets/catalog/v1/questions.sqlite?mode=ro", uri=True)) as db:
        for (record,) in db.execute("SELECT record FROM question WHERE kind='official'"):
            row = json.loads(record)
            original[row["sourceGroup"]][row["number"]] = row
    reports = [
        audit_source(args.review_directory, source, original[source["group"]])
        for source in sorted(sources, key=lambda source: (source["language"], source["group"]))
    ]
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(reports, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    if args.review_database is not None:
        write_review_database(args.review_directory, args.review_database, reports, original)
    for lang in ("en", "ru"):
        groups = [report for report in reports if report["language"] == lang]
        for key in ("extracted", "independentlyCheckedKeys", "diagramCrops"):
            print(f"{lang} {key}: {sum(group[key] for group in groups)}")
        for key in ("questionIssues", "keyMismatchPages", "textCrosscheckFlags", "diagramPixelDifferences",
                    "sourceDiagramDifferences"):
            print(f"{lang} {key}: " + ", ".join(f"{g['group']}={len(g[key])}" for g in groups if g[key]))


if __name__ == "__main__":
    main()
