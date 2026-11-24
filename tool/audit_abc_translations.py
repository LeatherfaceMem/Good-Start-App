"""Reconcile staged official A/B/C translations against the bundled Armenian catalog."""

import argparse
from collections import Counter, defaultdict
from contextlib import closing
from hashlib import sha256
import json
from pathlib import Path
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
    with fitz.open(pdf) as document:
        for index, page in enumerate(document, 1):
            rows = by_page[index]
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
        "validation": "source-staged; semantic answer alignment and visual review pending",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("review_directory", type=Path)
    parser.add_argument("output", type=Path)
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
    for lang in ("en", "ru"):
        groups = [report for report in reports if report["language"] == lang]
        for key in ("extracted", "independentlyCheckedKeys", "diagramCrops"):
            print(f"{lang} {key}: {sum(group[key] for group in groups)}")
        for key in ("questionIssues", "keyMismatchPages", "textCrosscheckFlags", "diagramPixelDifferences"):
            print(f"{lang} {key}: " + ", ".join(f"{g['group']}={len(g[key])}" for g in groups if g[key]))


if __name__ == "__main__":
    main()
