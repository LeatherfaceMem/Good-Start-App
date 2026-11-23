"""Verify and package the local Armenian A/B/C bank for debug review builds."""

import argparse
from collections import defaultdict
from contextlib import closing
from hashlib import sha256
import json
from pathlib import Path
import re
import shutil
import sqlite3
from tempfile import TemporaryDirectory

import fitz
from PIL import Image, ImageChops
import pdfplumber
from pypdf import PdfReader

from review_official_bank import OfficialIndex, fetch, INDEX


RECORD_END = re.compile(r"^Պատ\.\s*[.:\x60՛՝]*\s*(\d+)\s*$", re.M)
COVER_COUNT = re.compile(r"^\s*(\d+)\s+հարց\s*$", re.M)
ASSETS = "assets/official_review"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def normalized(text):
    return " ".join(text.split())


def verify_page(page, spatial, render, rows, snapshot, output):
    label = f"Group {rows[0]['sourceGroup']}, page {spatial.number + 1}"
    text = page.extract_text()
    blocks = RECORD_END.split(text)
    require(len(blocks) == 2 * len(rows) + 1, f"{label}: answer marker count")
    headings = [
        (int(word[4][:-1]), word[1])
        for word in spatial.get_text("words", sort=True)
        if 38 <= word[0] <= 48 and re.fullmatch(r"\d+\.", word[4])
    ]
    require([number for number, _ in headings] == [row["number"] for row in rows],
            f"{label}: question headings and order")
    images = [fitz.Rect(image["bbox"]) for image in spatial.get_image_info()]
    used = set()
    # The form uses horizontal rules between questions. Other vector marks in
    # the question area would need a visual check before including the page.
    for drawing in spatial.get_drawings():
        box = drawing["rect"]
        if box.y1 < headings[0][1] or box.y0 > spatial.rect.height - 32:
            continue
        if (all(abs(a - b) < 1 for a, b in zip(box, spatial.rect))
                and drawing["fill"] == (1.0, 1.0, 1.0)):
            continue
        require(
            (40 <= box.x0 <= 46 and 500 <= box.width <= 515 and box.height <= 1)
            or any(image.contains(box) for image in images),
            f"{label}: additional vector content at {box}",
        )
    page_image = render.to_image(resolution=144).original if images else None
    for i, row in enumerate(rows):
        question = f"{label}, question {row['number']}"
        printed = " ".join([
            f"{row['number']}. {row['prompt']}",
            *(f"{n}. {text}" for n, text in enumerate(row["options"], 1)),
        ])
        require(normalized(blocks[2 * i]).endswith(normalized(printed)),
                f"{question}: prompt or ordered options differ")
        key = int(blocks[2 * i + 1]) - 1
        require(row["key"] == row["printedKey"] == key and 0 <= key < len(row["options"]),
                f"{question}: printed key differs")
        start = headings[i][1]
        end = headings[i + 1][1] if i + 1 < len(headings) else spatial.rect.height - 32
        assigned = [(j, box) for j, box in enumerate(images) if start <= box.y0 < end]
        require(all(box.y1 <= end for _, box in assigned),
                f"{question}: an image crosses the question boundary")
        require(bool(assigned) == bool(row["image"]), f"{question}: diagram association differs")
        if not assigned:
            continue
        used.update(j for j, _ in assigned)
        box = fitz.Rect(assigned[0][1])
        for _, rect in assigned[1:]:
            box |= rect
        sx = page_image.width / spatial.rect.width
        sy = page_image.height / spatial.rect.height
        expected = page_image.crop(tuple(round(v * s) for v, s in zip(box, (sx, sy, sx, sy))))
        crop = snapshot / row["image"]
        with Image.open(crop) as actual:
            require(actual.size == expected.size and
                    not ImageChops.difference(actual.convert("RGB"), expected.convert("RGB")).getbbox(),
                    f"{question}: saved crop differs from the original PDF region")
        digest = sha256(actual_pixels(expected)).hexdigest()
        name = f"diagram-{digest}.png"
        if not (output / name).exists():
            shutil.copyfile(crop, output / name)
        row["image"] = f"{ASSETS}/{name}"
    require(len(used) == len(images), f"{label}: unassigned source images")


def actual_pixels(image):
    return f"{image.width}x{image.height}:".encode() + image.convert("RGB").tobytes()


def verify_group(snapshot, source, database, output):
    group = source["group"]
    pdf = snapshot / source["file"]
    require(sha256(pdf.read_bytes()).hexdigest() == source["sha256"],
            f"Group {group}: source PDF checksum has changed")
    rows = [
        json.loads(record)
        for (record,) in database.execute(
            """SELECT record FROM question
               WHERE category = 'ABC' AND language = 'hy' AND group_number = ?
               ORDER BY number""",
            (group,),
        )
    ]
    reader = PdfReader(pdf)
    cover = COVER_COUNT.search(reader.pages[0].extract_text())
    require(cover and int(cover[1]) == source["expected"], f"Group {group}: cover count")
    require([row["number"] for row in rows] == list(range(1, int(cover[1]) + 1)),
            f"Group {group}: question count or sequence differs")
    by_page = defaultdict(list)
    for row in rows:
        require(row["group"] == "ABC" and row["language"] == "hy"
                and row["sourceGroup"] == group and row["source"] == source["url"]
                and row["sourceDocumentSha256"] == source["sha256"]
                and row["id"] == f"abc-g{group}-q{row['number']}"
                and not row["extractionIssues"], f"Group {group}, question {row['number']}: provenance")
        by_page[row["sourcePage"]].append(row)
    require(set(by_page) == set(range(1, len(reader.pages) + 1)),
            f"Group {group}: page coverage differs")
    with fitz.open(pdf) as spatial, pdfplumber.open(pdf) as renderer:
        for index, page in enumerate(reader.pages):
            verify_page(page, spatial[index], renderer.pages[index], by_page[index + 1],
                        snapshot, output)
            renderer.pages[index].close()
    return rows


def build(snapshot, output, current_index):
    manifest = json.loads((snapshot / "manifest.json").read_text(encoding="utf-8"))
    index = OfficialIndex()
    index.feed(current_index)
    sources = sorted(
        (source for source in manifest["groups"]
         if source["category"] == "ABC" and source["language"] == "hy"),
        key=lambda source: source["group"],
    )
    require([source["group"] for source in sources] == list(range(1, 11)),
            "Expected all ten Armenian A/B/C groups")
    version = f"abc-hy-{manifest['version']}-internal-1"
    records = []
    summaries = []
    uri = (snapshot / "review.sqlite").resolve().as_uri() + "?mode=ro"
    with closing(sqlite3.connect(uri, uri=True)) as database:
        for source in sources:
            group = source["group"]
            require(index.sources.get(("abc", group)) == source["url"],
                    f"Group {group}: official PDF link changed")
            rows = verify_group(snapshot, source, database, output)
            summaries.append({
                "group": group, "source": source["url"], "expected": source["expected"],
                "imported": len(rows), "verifiedKeys": len(rows),
                "verifiedDiagrams": sum(row["image"] is not None for row in rows),
            })
            for row in rows:
                records.append({
                    name: row[name] for name in (
                        "id", "group", "language", "number", "sourceGroup", "source",
                        "sourcePage", "sourceDocumentSha256", "prompt", "options",
                        "key", "image", "verificationReference",
                    )
                } | {"origin": "official-review", "contentVersion": version})
    require(len({row["id"] for row in records}) == len(records), "Duplicate question IDs")
    bank = {"version": version, "source": INDEX, "distribution": "internal-review",
            "questions": records}
    (output / "bank.json").write_text(json.dumps(bank, ensure_ascii=False), encoding="utf-8")
    return {"groups": summaries, "assets": len(list(output.glob("diagram-*.png")))}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path)
    parser.add_argument("--check-live", action="store_true")
    args = parser.parse_args()
    index = (fetch(INDEX).decode("utf-8") if args.check_live else
             (args.snapshot / "source-index.html").read_text(encoding="utf-8"))
    destination = Path(ASSETS)
    Path("build").mkdir(exist_ok=True)
    with TemporaryDirectory(dir="build") as scratch:
        incoming = Path(scratch) / "incoming"
        incoming.mkdir()
        summary = build(args.snapshot, incoming, index)
        (incoming / ".gitkeep").touch()
        previous = Path(scratch) / "previous"
        if destination.exists():
            # Saved attempts can still reference diagrams from an older edition.
            for diagram in destination.glob("diagram-*.png"):
                if not (incoming / diagram.name).exists():
                    shutil.copyfile(diagram, incoming / diagram.name)
            destination.rename(previous)
        try:
            incoming.rename(destination)
        except OSError:
            if previous.exists():
                previous.rename(destination)
            raise
    report = json.dumps(summary, indent=2) + "\n"
    Path("build/abc-review-validation.json").write_text(report, encoding="utf-8")
    print(report)


if __name__ == "__main__":
    main()
