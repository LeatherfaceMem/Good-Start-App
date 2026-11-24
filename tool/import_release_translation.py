"""Add one audited official localization to the question-only catalog."""

import argparse
from contextlib import closing
from hashlib import sha256
import json
from pathlib import Path
import sqlite3
from tempfile import TemporaryDirectory

from draft_psychological_translations import draft
from review_assets import FIRST_AID_SOURCE, QUESTION_FIELDS, require, verify


def open_readonly(path):
    return sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)


def translated_official(original, staged, report, order):
    expected = (original["id"], original["sourceGroup"], original["number"])
    require((staged["id"], staged["sourceGroup"], staged["number"]) == expected,
            f"Source identity mismatch: {expected}")
    require(staged["source"] == report["url"]
            and staged["sourceDocumentSha256"] == report["sha256"]
            and staged["key"] == staged["printedKey"]
            and not staged["extractionIssues"],
            f"Unreconciled source: {expected}")
    row = {**original, **{key: staged[key] for key in (
        "language", "prompt", "options", "key", "source", "sourcePage", "sourceDocumentSha256",
    )}}
    source_group, number = expected[1:]
    first_aid = (
        source_group == 10 and original["sourceDocumentSha256"] == FIRST_AID_SOURCE
        and number not in (33, 34)
    )
    lang = staged["language"]
    topic = ("Первая помощь" if first_aid else f"Группа {source_group}") if lang == "ru" else (
        "First Aid" if first_aid else f"Group {source_group}"
    )
    reference = (
        f"Группа {source_group}, стр. {staged['sourcePage']}, вопрос {number}" if lang == "ru" else
        f"Group {source_group}, p. {staged['sourcePage']}, question {number}"
    )
    row.update({
        "verified": True,
        "topic": topic,
        "contentVersion": original["contentVersion"] + "-" + lang,
        "verificationReference": reference,
    })
    if first_aid:
        row["section"] = "firstAid"
    return display_record(original, row, order)


def display_record(original, row, order):
    return {
        "canonicalIdentity": f"hy:{original['id']}",
        "canonicalPrompt": original["prompt"],
        "canonicalOptions": original["options"],
        "question": {key: value for key, value in row.items() if key in QUESTION_FIELDS},
        "optionOrder": order,
    }


def build(catalog, review, manifest, decisions, language):
    sources = {
        g["group"]: g for g in json.loads(manifest.read_text(encoding="utf-8"))
        if g["language"] == language
    }
    choices = json.loads(decisions.read_text(encoding="utf-8"))["options"]
    require(set(sources) == set(range(1, 11)), "Expected all ten source editions")
    for report in sources.values():
        require(report["extracted"] == report["independentlyCheckedKeys"] and not any(
            report.get(key) for key in ("missingCanonicalNumbers", "extraSourceNumbers",
                                        "questionIssues", "keyMismatchPages", "textCrosscheckFlags",
                                        "sourceDiagramDifferences")
        ), f"Source audit needs review: {report['group']}")
    database = catalog / "questions.sqlite"
    with closing(open_readonly(review)) as source:
        candidates = dict(source.execute(
            "SELECT canonical_identity, record FROM translation_candidate WHERE language = ?", (language,)
        ))
    records = []
    with closing(open_readonly(database)) as current:
        for kind, raw in current.execute("SELECT kind, record FROM question ORDER BY kind, position"):
            original = json.loads(raw)
            identity = f"hy:{original['id']}"
            if kind == "official":
                row = translated_official(
                    original, json.loads(candidates[identity]),
                    sources[original["sourceGroup"]], choices[original["id"]],
                )
            else:
                row = draft(original, language, {"ru": 0, "en": 1}[language])
                row["question"]["verified"] = True
                row["question"]["contentVersion"] = original["contentVersion"] + "-" + language
            records.append((identity, language, json.dumps(row, ensure_ascii=False, separators=(",", ":"))))
        require(len(candidates) == len(choices) == 1050 and len(records) == 1127, "Incomplete language coverage")
        with TemporaryDirectory(prefix="good-start-catalog-", dir=catalog.parent) as folder:
            target = Path(folder)
            staged_db = target / "questions.sqlite"
            with closing(sqlite3.connect(staged_db)) as output, output:
                current.backup(output)
                output.execute("""CREATE TABLE IF NOT EXISTS question_translation (
                    canonical_identity TEXT NOT NULL, language TEXT NOT NULL, record TEXT NOT NULL,
                    PRIMARY KEY (canonical_identity, language)
                ) WITHOUT ROWID""")
                output.execute("DELETE FROM question_translation WHERE language = ?", (language,))
                output.executemany("INSERT INTO question_translation VALUES (?, ?, ?)", records)
            # Validate against the existing image directory before replacing the catalog.
            verify(target, required_languages=(language,), image_directory=catalog / "images")
            current.close()
            staged_db.replace(database)
    print("Catalog SHA-256:", sha256(database.read_bytes()).hexdigest())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("review", type=Path)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("decisions", type=Path)
    parser.add_argument("--language", choices=("ru", "en"), required=True)
    args = parser.parse_args()
    build(Path("assets/catalog/v1"), args.review, args.manifest, args.decisions, args.language)


if __name__ == "__main__":
    main()
