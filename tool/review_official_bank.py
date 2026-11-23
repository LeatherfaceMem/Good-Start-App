"""Download the Armenian Road Police PDFs and build an offline review database."""

import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import hashlib
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import sqlite3
from types import SimpleNamespace
from urllib.parse import urljoin, urlsplit
from urllib.request import Request, urlopen

import pdfplumber

from stage_bank import stage_pdf

INDEX = "https://roadpolice.am/hy/viv-exam"
HOSTS = {"roadpolice.am", "www.roadpolice.am"}
ARMENIAN_PDF = re.compile(r"/exam/(abc|dt)/hy/(\d+)\.pdf")
GROUPS = [(category, number) for category in ("abc", "dt") for number in range(1, 11)]


class OfficialIndex(HTMLParser):
    def __init__(self):
        super().__init__()
        self.sources = {}

    def handle_starttag(self, tag, attrs):
        href = dict(attrs).get("href")
        if tag != "a" or not href:
            return
        url = urljoin(INDEX, href)
        parsed = urlsplit(url)
        match = ARMENIAN_PDF.fullmatch(parsed.path)
        if match and parsed.hostname in HOSTS and parsed.scheme == "https":
            key = (match[1], int(match[2]))
            previous = self.sources.setdefault(key, url)
            if previous != url:
                raise ValueError(f"Multiple Armenian PDF links for {key}")


def fetch(url):
    request = Request(url, headers={"User-Agent": "GoodStart-OfficialBankReview/1.0"})
    with urlopen(request, timeout=45) as response:
        final = urlsplit(response.url)
        if final.hostname not in HOSTS or final.scheme != "https":
            raise ValueError(f"Unexpected redirect for {url}")
        return response.read()


def download(output, key, url):
    category, number = key
    body = fetch(url)
    if not body.startswith(b"%PDF-") or not body.rstrip().endswith(b"%%EOF"):
        raise ValueError(f"Invalid or truncated PDF: {url}")
    pdf = output / "official" / category / "hy" / f"group_{number:02}.pdf"
    pdf.parent.mkdir(parents=True, exist_ok=True)
    pdf.write_bytes(body)
    return pdf


def review_group(output, key, url, pdf):
    category, number = key
    with pdfplumber.open(pdf) as document:
        pages = len(document.pages)
        cover = document.pages[0].extract_text().splitlines()[:3]
    if len(cover) != 3 or cover[0].split() != ["ԽՈՒՄԲ", str(number)] or (
        cover[2].split()[0].lower() != category
    ):
        raise ValueError(f"Unexpected cover for {url}: {cover!r}")

    crops = output / "groups" / f"{category}-{number:02}"
    crops.mkdir(parents=True)
    args = SimpleNamespace(
        input=pdf, group=category.upper(), language="hy", number=number,
        source=url, section=None, topic=None,
    )
    rows, issues, expected = stage_pdf(args, crops)
    image_count = missing = 0
    database_rows = []
    for row in rows:
        row["sourceDocument"] = pdf.relative_to(output).as_posix()
        database_row = dict(row)
        if row["image"]:
            crop = crops / row["image"]
            image_count += 1
            missing += not crop.is_file()
            database_row["image"] = crop.relative_to(output).as_posix()
        database_rows.append(database_row)
    ids = Counter(row["id"] for row in rows)
    keys = sum(row["key"] is not None for row in rows)
    duplicates = sum(count - 1 for count in ids.values())
    parsing_issues = sum(bool(row["extractionIssues"]) for row in rows)
    summary = {
        "category": category.upper(), "group": number, "language": "hy",
        "url": url, "file": pdf.relative_to(output).as_posix(),
        "sha256": hashlib.sha256(pdf.read_bytes()).hexdigest(),
        "pages": pages, "expected": expected, "extracted": len(rows),
        "explicitKeys": keys, "imageCrops": image_count, "missingCrops": missing,
        "duplicateIds": duplicates, "parsingIssues": parsing_issues,
        "editorVerified": 0, "imagesVerified": 0,
        "reviewRequired": len(rows), "productionImported": 0,
        "productionApproval": "pending", "documentIssues": issues,
        "structureReconciled": (expected == len(rows) == keys and not
                                (issues or missing or duplicates or parsing_issues)),
    }
    return summary, rows, database_rows, crops


def build_review(output, version, html):
    index = OfficialIndex()
    index.feed(html)
    if set(index.sources) != set(GROUPS):
        raise ValueError("The official index does not contain exactly ten Armenian links per category")
    output.mkdir(parents=True, exist_ok=False)
    (output / "source-index.html").write_text(html, encoding="utf-8")

    reviews = []
    with ThreadPoolExecutor(max_workers=4) as downloads:
        for category in ("abc", "dt"):
            category_groups = [key for key in GROUPS if key[0] == category]
            pending = {
                key: downloads.submit(download, output, key, index.sources[key])
                for key in category_groups
            }
            for key in category_groups:
                reviews.append(review_group(output, key, index.sources[key], pending[key].result()))

    summaries = [summary for summary, _, _, _ in reviews]
    manifest = {"version": version, "index": INDEX, "permission": None, "groups": summaries}
    with sqlite3.connect(output / "review.sqlite") as db:
        db.execute("PRAGMA foreign_keys = ON")
        db.execute("CREATE TABLE edition (version TEXT PRIMARY KEY, index_url TEXT NOT NULL)")
        db.execute("INSERT INTO edition VALUES (?, ?)", (version, INDEX))
        db.execute(
            """CREATE TABLE source_group (
                category TEXT, group_number INTEGER, provenance TEXT NOT NULL,
                PRIMARY KEY (category, group_number)
            )"""
        )
        db.execute(
            """CREATE TABLE question (
                id TEXT NOT NULL, language TEXT NOT NULL, category TEXT NOT NULL,
                group_number INTEGER NOT NULL, number INTEGER NOT NULL,
                source_page INTEGER NOT NULL, record TEXT NOT NULL,
                PRIMARY KEY (id, language),
                UNIQUE (language, category, group_number, number),
                FOREIGN KEY (category, group_number) REFERENCES source_group
            )"""
        )
        for summary, rows, database_rows, crops in reviews:
            (crops / "review.json").write_text(json.dumps({
                "version": version, "source": summary["url"], "permission": None,
                "report": {**summary, "declared": summary["expected"]}, "questions": rows,
            }, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            db.execute("INSERT INTO source_group VALUES (?, ?, ?)", (
                summary["category"], summary["group"], json.dumps(summary),
            ))
            db.executemany("INSERT INTO question VALUES (?, ?, ?, ?, ?, ?, ?)", (
                (row["id"], row["language"], row["group"], row["sourceGroup"],
                 row["number"], row["sourcePage"], json.dumps(row, ensure_ascii=False))
                for row in database_rows
            ))
        if db.execute("PRAGMA integrity_check").fetchone() != ("ok",):
            raise RuntimeError("Review database failed SQLite integrity check")
        manifest["reviewDatabaseRows"] = db.execute("SELECT count(*) FROM question").fetchone()[0]
    (output / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8",
    )
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New directory outside Flutter assets")
    parser.add_argument("--version", required=True)
    args = parser.parse_args()
    if args.output.resolve().is_relative_to(Path("assets").resolve()):
        parser.error("Use a local review directory outside Flutter assets")
    manifest = build_review(args.output, args.version, fetch(INDEX).decode("utf-8"))
    print(f"Downloaded {len(manifest['groups'])} PDFs and indexed "
          f"{manifest['reviewDatabaseRows']} rows for editorial review.")
    if not all(group["structureReconciled"] for group in manifest["groups"]):
        raise SystemExit("Resolve the structural discrepancies in manifest.json")


if __name__ == "__main__":
    main()
