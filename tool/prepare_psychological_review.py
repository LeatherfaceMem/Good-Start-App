"""Package the authorized local snapshots for the internal review flavors."""

import argparse
from hashlib import sha256
from html import unescape
import json
from pathlib import Path
import re
from shutil import copyfile
from tempfile import TemporaryDirectory
from urllib.parse import quote, urljoin


BIBIP = "https://bibip.am/hy/practice/11"
BIBIP_FEED = "https://bibip.am/api/practice/questions?group=11&locale=hy"
VARORD = "https://varord.am/" + quote("քննական-հարցեր/հոգեբանական-թեստեր", safe="/")
VARORD_KEY = "https://varord.am/media/com_quiz/js/daltonizm.js"
ASSETS = "assets/psychological_review"
# Same plates under different crops/encodings. The original keys agree.
DUPLICATE_PLATES = {**{i: i + 10 for i in range(1, 8)}, 9: 18}


def bibip_questions(directory):
    data = json.loads((directory / "bibip.json").read_bytes())["questions"]
    for question in sorted(data, key=lambda item: item["order"]):
        options = question["options"]
        keys = [i for i, option in enumerate(options) if option["id"] == question["correctOptionId"]]
        if len(keys) != 1:
            raise ValueError(f"Expected one bibip key for {question['id']}")
        image_url = urljoin(BIBIP, question["imagePath"])
        yield (
            f"bibip-psych-{question['id']}", question["order"], question["text"],
            [option["text"] for option in options], keys[0], BIBIP, "bibip.am",
            BIBIP_FEED, image_url, directory / f"{question['id']}{Path(image_url).suffix}",
        )


def varord_questions(directory):
    page = (directory / "varord.html").read_text(encoding="utf-8")
    questions = re.split(r'<div id="q_(\d+)"', page)[1:]
    for number, body in zip(questions[::2], questions[1::2]):
        image = re.search(r'<img src\s*=\s*"(/images/hogebanakan/h\d+\.jpg)"', body)
        prompt = re.search(r"<h3>\s*(.*?)\s*</h3>", body, re.S)
        options = re.findall(r'value="([^"]*)" data-rs="(ok|no)"', body)
        keys = [i for i, (_, correct) in enumerate(options) if correct == "ok"]
        if image is None or prompt is None or len(keys) != 1:
            raise ValueError(f"Incomplete Varord question {number}")
        yield (
            f"varord-psych-{number}", int(number), unescape(prompt[1]),
            [unescape(text).strip() for text, _ in options], keys[0], VARORD, "varord.am",
            VARORD_KEY, urljoin(VARORD, image[1]), directory / f"v{number}.jpg",
        )


def make_record(raw, output, save_image=True):
    question_id, number, prompt, options, key, source, provider, evidence, image_url, image = raw
    if not prompt.strip() or not 2 <= len(options) <= 5 or any(not item.strip() for item in options):
        raise ValueError(f"Invalid question or options for {question_id}")
    body = image.read_bytes()
    if body.startswith(b"\x89PNG\r\n\x1a\n"):
        extension = ".png"
    elif body.startswith(b"\xff\xd8") and body.endswith(b"\xff\xd9"):
        extension = ".jpg"
    else:
        raise ValueError(f"Invalid original image for {question_id}")
    digest = sha256(body).hexdigest()
    file_name = f"{digest}{extension}"
    if save_image:
        (output / file_name).write_bytes(body)
    return {
        "id": question_id, "sourceOrder": number, "prompt": prompt, "options": options,
        "key": key, "source": source, "sourceProvider": provider, "sourceImage": image_url,
        "imageSha256": digest, "image": f"{ASSETS}/{file_name}",
        "language": "hy", "group": "ABC", "section": "psychological",
        "topic": "Հոգեբանական հարցեր", "origin": "third-party-psychological",
        "verified": True, "verificationReference": evidence,
    }


def prepare(directory, output):
    bibip = [make_record(q, output) for q in bibip_questions(directory)]
    varord = [make_record(q, output, q[1] not in DUPLICATE_PLATES) for q in varord_questions(directory)]
    if [q["sourceOrder"] for q in bibip] != list(range(1, 77)) or [
        q["sourceOrder"] for q in varord
    ] != list(range(1, 10)):
        raise ValueError("Unexpected source snapshots; review counts and duplicate decisions")
    by_order = {q["sourceOrder"]: q for q in bibip}
    records = list(bibip)
    for alternate in varord:
        number = alternate["sourceOrder"]
        if number not in DUPLICATE_PLATES:
            records.append(alternate)
            continue
        kept = by_order[DUPLICATE_PLATES[number]]
        if kept["options"][kept["key"]].casefold() != alternate["options"][alternate["key"]].casefold():
            raise ValueError(f"Duplicate answer keys disagree for Varord {number}")
        kept.setdefault("alternateSources", []).append({
            key: alternate[key] for key in (
                "id", "sourceOrder", "source", "sourceProvider", "sourceImage",
                "imageSha256", "verificationReference",
            )
        })
    if len({q["id"] for q in records}) != len(records) or len({
        q["imageSha256"] for q in records
    }) != len(records):
        raise ValueError("Unexpected duplicate record or exact image")
    version = "psych-hy-v9-" + sha256(json.dumps(records, ensure_ascii=False).encode()).hexdigest()[:12]
    for question in records:
        question["contentVersion"] = version
    bank = {
        "version": version, "source": BIBIP, "distribution": "internal-review",
        "questions": records,
    }
    (output / "bank.json").write_text(json.dumps(bank, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return bank


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshots", type=Path)
    args = parser.parse_args()
    destination = Path(ASSETS)
    with TemporaryDirectory(dir="build") as scratch:
        incoming = Path(scratch) / "incoming"
        incoming.mkdir()
        bank = prepare(args.snapshots, incoming)
        (incoming / ".gitkeep").touch()
        previous = Path(scratch) / "previous"
        if destination.exists():
            # Older SQLite attempts can still refer to previously bundled plates.
            for file in destination.iterdir():
                if file.suffix in (".png", ".jpg") and not (incoming / file.name).exists():
                    copyfile(file, incoming / file.name)
            destination.rename(previous)
        try:
            incoming.rename(destination)
        except OSError:
            if previous.exists():
                previous.rename(destination)
            raise
    print(f"{bank['version']}: {len(bank['questions'])} questions, {len(DUPLICATE_PLATES)} duplicate plates merged")


if __name__ == "__main__":
    main()
