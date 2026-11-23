"""Pack, install, or verify the private Good Start review assets."""

import argparse
from hashlib import file_digest
import json
from pathlib import Path
import re
import shutil
from tempfile import TemporaryDirectory
from zipfile import BadZipFile, ZIP_DEFLATED, ZipFile


OFFICIAL = "official_review"
PSYCHOLOGICAL = "psychological_review"
GROUP_COUNTS = (147, 82, 59, 181, 136, 95, 127, 53, 119, 51)
FIRST_AID_SOURCE = "f78ba265c35920e99f6f8c830ac41c82ffb696437e7f2a3f260a956b86d56c0d"
ARCHIVE_MEMBER = re.compile(
    r"(?:" + OFFICIAL + r"/(?:bank\.json|diagram-[0-9a-f]{64}\.png)|"
    + PSYCHOLOGICAL + r"/(?:bank\.json|[0-9a-f]{64}\.(?:png|jpg)))"
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    with path.open("rb") as stream:
        return file_digest(stream, "sha256").hexdigest()


def verify(assets):
    files = set()
    seen = set()
    for directory, count in ((OFFICIAL, sum(GROUP_COUNTS)), (PSYCHOLOGICAL, 77)):
        bank_path = f"{directory}/bank.json"
        bank = json.loads((assets / bank_path).read_text(encoding="utf-8"))
        rows = bank["questions"]
        version = bank["version"]
        require(bank["distribution"] == "internal-review" and len(rows) == count,
                f"{directory}: expected an internal review bank with {count} questions")
        files.add(bank_path)
        images = set()
        for row in rows:
            identity = row["id"]
            options = row["options"]
            key = row["key"]
            require(identity not in seen and row["language"] == "hy" and row["group"] == "ABC"
                    and row["contentVersion"] == version and bool(row["prompt"].strip())
                    and bool(row["verificationReference"]) and len(options) >= 2
                    and all(option.strip() for option in options)
                    and type(key) is int and 0 <= key < len(options),
                    f"{directory}: invalid question or answer mapping for {identity}")
            seen.add(identity)
            image = row.get("image")
            if directory == PSYCHOLOGICAL:
                require(row["section"] == "psychological" and row["verified"] is True and image,
                        f"{directory}: unverified question or missing image for {identity}")
            if image:
                require(image.startswith("assets/"), f"{identity}: invalid Flutter asset path")
                member = image.removeprefix("assets/")
                require(member.startswith(f"{directory}/") and ARCHIVE_MEMBER.fullmatch(member)
                        and not member.endswith("/bank.json"),
                        f"{identity}: unexpected image path")
                path = assets / member
                require(path.is_file() and path.stat().st_size > 0, f"Missing image: {member}")
                if directory == PSYCHOLOGICAL:
                    require(digest(path) == row["imageSha256"] == path.stem,
                            f"{identity}: psychological image checksum mismatch")
                images.add(member)
        if directory == OFFICIAL:
            expected = [(group, number) for group, size in enumerate(GROUP_COUNTS, 1)
                        for number in range(1, size + 1)]
            require([(row["sourceGroup"], row["number"]) for row in rows] == expected,
                    "Official bank: unexpected group sizes, order or numbered practice coverage")
            require(all(row["origin"] == "official-review" for row in rows),
                    "Official bank: missing verified review provenance")
            require(sum(bool(row.get("image")) for row in rows) == 715 and len(images) == 706,
                    "Official bank: expected 715 illustrated questions using 706 diagrams")
            require(all(row["sourceDocumentSha256"] == FIRST_AID_SOURCE
                        for row in rows if row["sourceGroup"] == 10),
                    "Official bank: Group 10 differs from the audited first-aid source")
        else:
            require(len(images) == count, "Psychological bank: expected 77 distinct images")
        files.update(images)
    print("Verified 1,050 A/B/C questions, 706 traffic diagrams, and 77 psychological questions and images.")
    return files


def pack(assets, destination):
    files = verify(assets)
    destination.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(destination, "w", compression=ZIP_DEFLATED) as archive:
        for member in sorted(files):
            archive.write(assets / member, member)
    print(f"SHA-256: {digest(destination)}")


def install(assets, source, checksum):
    require(re.fullmatch(r"[0-9a-fA-F]{64}", checksum), "Invalid review archive SHA-256")
    require(digest(source) == checksum.lower(), "Review archive SHA-256 mismatch")
    with TemporaryDirectory(dir=assets.resolve().parent) as temporary:
        staged = Path(temporary)
        with ZipFile(source) as archive:
            members = archive.namelist()
            require(len(members) == len(set(members)) == 785
                    and all(ARCHIVE_MEMBER.fullmatch(member) for member in members),
                    "Review archive has duplicate, missing or unexpected files")
            archive.extractall(staged)
        require(verify(staged) == set(members), "Review archive contains unreferenced files")
        for directory in (OFFICIAL, PSYCHOLOGICAL):
            target = assets / directory
            require(not target.exists() or all(path.name == ".gitkeep" for path in target.iterdir()),
                    f"{target}: expected a clean checkout before installing review assets")
        for directory in (OFFICIAL, PSYCHOLOGICAL):
            shutil.copytree(staged / directory, assets / directory, dirs_exist_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--assets", type=Path, default=Path("assets"))
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("verify")
    commands.add_parser("pack").add_argument("archive", type=Path)
    installer = commands.add_parser("install")
    installer.add_argument("archive", type=Path)
    installer.add_argument("checksum")
    args = parser.parse_args()
    try:
        if args.command == "pack":
            pack(args.assets, args.archive)
        elif args.command == "install":
            install(args.assets, args.archive, args.checksum)
        else:
            verify(args.assets)
    except (OSError, ValueError, TypeError, KeyError, BadZipFile) as error:
        parser.exit(1, f"Review assets: {error}\n")


if __name__ == "__main__":
    main()
