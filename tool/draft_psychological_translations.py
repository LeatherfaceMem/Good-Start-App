"""Generate review drafts without copying, recoloring, or publishing plate images."""

import argparse
from contextlib import closing
import json
from pathlib import Path
import sqlite3


PROMPTS = {
    "Ո՞ր թիվն է պատկերված նկարում:": ("Какое число изображено на рисунке?", "What number is shown in the image?"),
    "Ի՞նչ է պատկերված նկարում:": ("Что изображено на рисунке?", "What is shown in the image?"),
    "Ի՞նչ եք տեսնում նկարում։": ("Что вы видите на рисунке?", "What do you see in the image?"),
    "Ի՞նչ պատկեր եք տեսնում նկարում։": ("Какую фигуру вы видите на рисунке?", "What shape do you see in the image?"),
    "Ո՞ր թվերն են պատկերված նկարում:": ("Какие числа изображены на рисунке?", "What numbers are shown in the image?"),
}
OPTIONS = {
    "Ոչինչ չեմ տեսնում։": ("Ничего не вижу.", "I don't see anything."),
    "Շրջան": ("Круг", "Circle"),
    "Եռանկյուն": ("Треугольник", "Triangle"),
    "Քառակուսի": ("Квадрат", "Square"),
    "Եռանկյուն և շրջան": ("Треугольник и круг", "Triangle and circle"),
    "Շրջան և եռանկյուն": ("Круг и треугольник", "Circle and triangle"),
    "Եռանկյուն և քառակուսի": ("Треугольник и квадрат", "Triangle and square"),
    "Շրջան և քառակուսի": ("Круг и квадрат", "Circle and square"),
    "Քառակուսի և շրջան": ("Квадрат и круг", "Square and circle"),
    "Շրջան և շրջան": ("Круг и круг", "Circle and circle"),
    "Եռանկյուն և եռանկյուն": ("Треугольник и треугольник", "Triangle and triangle"),
    "2 եռանկյուն և քառակուսի": ("Два треугольника и квадрат", "Two triangles and a square"),
    "9 և եռանկյուն": ("9 и треугольник", "9 and a triangle"),
    "Նկարում ոչինչ չկա:": ("На рисунке ничего нет.", "There is nothing in the image."),
    "Նկարում թիվ չկա:": ("На рисунке нет числа.", "There is no number in the image."),
    "Նկարում թիվ չկա։": ("На рисунке нет числа.", "There is no number in the image."),
    "Ոչինչ": ("Ничего", "Nothing"),
}


def option_text(text, language_index):
    if text.isdecimal():
        return text
    parts = text.split(" և ")
    if len(parts) == 2 and all(part.isdecimal() for part in parts):
        return (" и ", " and ")[language_index].join(parts)
    return OPTIONS[text][language_index]


def draft(row, language, index):
    translated = {
        **row,
        "verified": False,
        "language": language,
        "prompt": PROMPTS[row["prompt"]][index],
        "options": [option_text(option, index) for option in row["options"]],
        "topic": ("Психологические упражнения", "Psychological practice")[index],
    }
    return {
        "canonicalIdentity": f"hy:{row['id']}",
        "canonicalPrompt": row["prompt"],
        "canonicalOptions": row["options"],
        "question": translated,
        "optionOrder": list(range(len(row["options"]))),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.output.resolve().is_relative_to(Path("assets").resolve()):
        parser.error("Write drafts outside app assets")
    catalog = Path("assets/catalog/v1/questions.sqlite").resolve()
    with closing(sqlite3.connect(catalog.as_uri() + "?mode=ro", uri=True)) as db:
        rows = [json.loads(record) for (record,) in db.execute(
            "SELECT record FROM question WHERE kind = 'psychological' ORDER BY position"
        )]
    document = {
        "status": "Unofficial translation drafts. Editorial review and image reuse status pending.",
        "translations": [
            draft(row, language, index)
            for index, language in enumerate(("ru", "en"))
            for row in rows
        ],
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Drafted {len(rows)} Russian and {len(rows)} English items with unchanged keys and image references")


if __name__ == "__main__":
    main()
