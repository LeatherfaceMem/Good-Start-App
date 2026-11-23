"""Stage local question sources for editor review. This never writes app assets."""

import argparse
import csv
import hashlib
import json
import re
from html.parser import HTMLParser
from pathlib import Path
from shutil import copyfile
from urllib.parse import urlparse

# A decimal at the start of a wrapped line (for example, 3.5) is still text.
NUMBER = re.compile(r"^(\d+)[.)](?:\s+(.*)|$)")
ANSWER = re.compile(r"^(?:Պատ\.|Պատասխան|Answer|Ответ)\s*[.:`՛՝]*\s*(\d+)\s*$", re.I)
FOOTER = re.compile(r"^(?:Էջ|page|стр\.?)\s+\d+\s*/\s*\d+\s*$", re.I)
TOTAL = re.compile(r"^(\d+)\s+(?:հարց|questions?|вопрос\w*)$", re.I)


def parse_block(lines):
    """Read explicit, printed option order and answer marker from one row."""
    question_number, first = NUMBER.fullmatch(lines[0]["text"]).groups()
    prompt, options, printed, problems = [first or ""], [], [], []
    option_labels = []
    for line in lines[1:]:
        text = line["text"]
        if marker := ANSWER.fullmatch(text):
            printed.append(int(marker[1]))
        elif printed:
            problems.append("Unexpected text after the answer marker")
        elif 65 <= line["x0"] <= 75 and (option := NUMBER.fullmatch(text)):
            option_labels.append(int(option[1]))
            options.append([option[2] or ""])
        elif options:
            options[-1].append(text)
        else:
            prompt.append(text)
    prompt = " ".join(prompt).strip()
    options = [" ".join(parts).strip() for parts in options]
    if not prompt or any(not option for option in options):
        problems.append("Empty prompt or option")
    if not 2 <= len(options) <= 5 or option_labels != list(range(1, len(options) + 1)):
        problems.append("Option numbering or boundaries need review")
    key = None
    if len(printed) == 1 and 1 <= printed[0] <= len(options):
        key = printed[0] - 1
    else:
        problems.append("Missing, ambiguously repeated, or out-of-range explicit answer")
    return int(question_number), prompt, options, key, problems


def stage_pdf(args, destination):
    import pdfplumber

    if not (args.language and args.group and args.number):
        raise ValueError("PDF staging needs --language, --group and --number")
    records, document_issues, declared = [], [], None
    document = args.input.name
    fingerprint = hashlib.sha256(args.input.read_bytes()).hexdigest()
    stem = f"{args.group.lower()}-{args.language}-{args.number}"
    with pdfplumber.open(args.input) as book:
        for page in book.pages:
            lines = page.extract_text_lines(return_chars=False)
            for line in lines if page.page_number == 1 else []:
                if count := TOTAL.fullmatch(line["text"].strip()):
                    declared = int(count[1])
            lines = [line for line in lines if not FOOTER.fullmatch(line["text"].strip())]
            headings = [
                index for index, line in enumerate(lines)
                if 38 <= line["x0"] <= 48 and NUMBER.fullmatch(line["text"])
            ]
            if not headings:
                document_issues.append(f"Page {page.page_number}: no recognized question markers")
            used = set()
            rendered = None
            for start, end in zip(headings, headings[1:] + [len(lines)]):
                block = lines[start:end]
                number, prompt, options, key, problems = parse_block(block)
                extraction_issues = list(problems)
                lower = block[0]["top"]
                upper = lines[end]["top"] if end < len(lines) else page.height - 32
                images = [
                    (i, im) for i, im in enumerate(page.images)
                    if lower <= im["top"] and im["bottom"] <= upper
                ]
                image = None
                if images:
                    used.update(i for i, _ in images)
                    # Rasterize only the diagram area on the same page as the question.
                    left = min(im["x0"] for _, im in images)
                    right = max(im["x1"] for _, im in images)
                    top = min(im["top"] for _, im in images)
                    bottom = max(im["bottom"] for _, im in images)
                    if rendered is None:
                        rendered = page.to_image(resolution=144).original
                    sx, sy = rendered.width / page.width, rendered.height / page.height
                    image = f"{stem}-{number:04d}-p{page.page_number}.png"
                    rendered.crop((round(left*sx), round(top*sy), round(right*sx), round(bottom*sy))).save(destination / image)
                    problems.append("Review diagram crop against the source page")
                    if len(images) > 1:
                        problems.append("Multiple image objects share this diagram crop")
                else:
                    problems.append("Confirm the source page has no additional illustration")
                if not args.section:
                    problems.append("Assign the statutory section for exam quotas")
                records.append({
                    "id": f"{args.group.lower()}-g{args.number}-q{number}",
                    "number": number,
                    "sourceGroup": args.number,
                    "language": args.language,
                    "group": args.group,
                    "section": args.section,
                    "topic": args.topic,
                    "source": args.source,
                    "sourceDocument": document,
                    "sourceDocumentSha256": fingerprint,
                    "sourcePage": page.page_number,
                    "prompt": prompt,
                    "options": options,
                    "key": key,
                    "printedKey": key,
                    "image": image,
                    "sets": [],
                    "verificationReference": f"{document}, p. {page.page_number}, question {number}, printed answer" if key is not None else None,
                    "verified": False,
                    "extractionIssues": extraction_issues,
                    "reviewReasons": problems,
                })
            if len(used) != len(page.images):
                document_issues.append(f"Page {page.page_number}: {len(page.images) - len(used)} unassigned image objects")
    numbers = [r["number"] for r in records]
    if declared is None or numbers != list(range(1, (declared or len(numbers)) + 1)):
        document_issues.append(f"Question sequence needs reconciliation (declared {declared}, extracted {len(numbers)})")
    return records, document_issues, declared


class EmbeddedManifest(HTMLParser):
    def __init__(self):
        super().__init__()
        self.parts = []
        self.is_manifest = False

    def handle_starttag(self, tag, attrs):
        self.is_manifest = tag == "script" and dict(attrs).get("id") == "good-start-question-bank"

    def handle_endtag(self, tag):
        if tag == "script":
            self.is_manifest = False

    def handle_data(self, data):
        if self.is_manifest:
            self.parts.append(data)


def stage_structured(path, destination):
    if path.suffix.lower() == ".csv":
        with path.open(encoding="utf-8-sig", newline="") as stream:
            rows = list(csv.DictReader(stream))
        for row in rows:
            for field in ("options", "sets", "key", "number", "sourceGroup", "sourcePage"):
                row[field] = json.loads(row[field]) if row.get(field) else None
    else:
        raw = path.read_text(encoding="utf-8-sig")
        if path.suffix.lower() == ".html":
            reader = EmbeddedManifest()
            reader.feed(raw)
            raw = "".join(reader.parts)
        document = json.loads(raw)
        rows = document if isinstance(document, list) else document["questions"]
    for row in rows:
        row["verified"] = False
        row["reviewReasons"] = []
        if not row.get("verificationReference") or not isinstance(row.get("key"), int):
            row["reviewReasons"].append("Verify the answer against its authoritative source")
        if filename := row.get("image"):
            if Path(filename).name != filename or not (path.parent / filename).is_file():
                row["reviewReasons"].append("Diagram is missing or requires manual attachment")
            else:
                copyfile(path.parent / filename, destination / filename)
    return rows, [], len(rows)


def combine_reviews(path, destination):
    rows, issues, declared = [], [], 0
    files = sorted(path.glob("*/review.json"))
    if not files:
        raise ValueError("No staged review directories found")
    for file in files:
        data = json.loads(file.read_text(encoding="utf-8"))
        stated = data["report"].get("declared")
        declared = declared + stated if declared is not None and stated is not None else None
        issues.extend(f"{file.parent.name}: {issue}" for issue in data["report"]["documentIssues"])
        for row in data["questions"]:
            if filename := row.get("image"):
                if Path(filename).name != filename:
                    raise ValueError(f"Invalid staged diagram filename: {filename}")
                target = destination / filename
                source = file.parent / filename
                if target.exists() and source.read_bytes() != target.read_bytes():
                    raise ValueError(f"Staged diagram name collision: {filename}")
                if not target.exists():
                    copyfile(source, target)
            row["verified"] = False
            rows.append(row)
    return rows, issues, declared


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path, help="new staging directory outside app assets")
    parser.add_argument("--version", required=True)
    parser.add_argument("--source", required=True)
    parser.add_argument("--group", choices=("ABC", "DT"))
    parser.add_argument("--language", choices=("hy", "ru", "en"))
    parser.add_argument("--number", type=int)
    parser.add_argument("--section")
    parser.add_argument("--topic")
    args = parser.parse_args()
    source = urlparse(args.source)
    if source.scheme != "https" or not source.hostname:
        parser.error("--source needs a valid HTTPS URL")
    assets = Path("assets").resolve()
    if args.output.resolve().is_relative_to(assets):
        parser.error("Review staging must be outside app assets")
    args.output.mkdir(parents=True, exist_ok=False)
    suffix = args.input.suffix.lower()
    if args.input.is_dir():
        rows, issues, declared = combine_reviews(args.input, args.output)
    elif suffix == ".pdf":
        rows, issues, declared = stage_pdf(args, args.output)
    elif suffix in {".json", ".csv", ".html"}:
        rows, issues, declared = stage_structured(args.input, args.output)
    else:
        parser.error("Use PDF, JSON, CSV, or HTML with an embedded Good Start manifest")
    report = {
        "declared": declared,
        "reviewRequired": len(rows),
        "explicitKeys": sum(row.get("key") is not None for row in rows),
        "diagrams": sum(row.get("image") is not None for row in rows),
        "imported": 0,
        "documentIssues": issues,
    }
    result = {"version": args.version, "source": args.source, "permission": None,
              "report": report, "questions": rows}
    (args.output / "review.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=True))


if __name__ == "__main__":
    main()
