"""Build the runtime translation map for a previously extracted 3.0.0.0 payload."""
import argparse
import base64
from collections import Counter
import json
from pathlib import Path
import re


def decode_literal(value):
    if value.startswith('"') and value.endswith('"'):
        return json.loads(value)
    return value


def encode_tsv(text):
    return base64.b64encode(text.encode("utf-8")).decode("ascii")


def format_items(value):
    return Counter(re.findall(r"(?<!\{)\{[0-9]+(?:[^{}]*)\}(?!\})", value))


def load_inventory(path):
    values = Counter()
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        match = re.search(r'ldstr ("(?:\\.|[^"\\])*")\s*$', line)
        if match:
            try:
                values[json.loads(match.group(1))] += 1
            except ValueError:
                pass
    return values


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inventory", type=Path, required=True)
    parser.add_argument("--output", type=Path)
    arguments = parser.parse_args()
    staged = {}
    translations = {}
    files = {}
    unexplained = []
    occurrences = Counter()

    for row in Path(__file__).with_name("runtime-phrases.txt").read_text(
        encoding="utf-8-sig"
    ).splitlines():
        if not row or row.startswith("#"):
            continue
        if row.startswith("[") and row.endswith("]"):
            names = row[1:-1].split(",")
            continue
        original, translated = (decode_literal(x) for x in row.split("\t"))
        if format_items(original) != format_items(translated):
            raise ValueError(f"Format placeholders changed for {original!r}")
        if (original.endswith("\r\n"), original.endswith("\n")) != (
            translated.endswith("\r\n"), translated.endswith("\n")
        ):
            raise ValueError(f"Line ending changed for {original!r}")
        if translations.setdefault(original, translated) != translated:
            raise ValueError(f"Inconsistent translation for {original!r}")
        for name in names:
            if name == "*":
                staged[(name, original)] = translated
                continue
            if name not in files:
                files[name] = load_inventory(arguments.inventory / (name + ".txt"))
            count = files[name][original]
            if count == 0:
                unexplained.append((name, original))
                continue
            if (name, original) in staged:
                raise ValueError(f"Repeated map entry for {name}: {original!r}")
            staged[(name, original)] = translated
            occurrences[name] += count

    if unexplained:
        for name, original in unexplained:
            print(f"Absent literal in {name}: {original!r}")
        raise SystemExit(f"{len(unexplained)} unreconciled literals")
    output = arguments.output or Path(__file__).with_name("runtime-translations.tsv")
    with output.open("w", encoding="utf-8", newline="\n") as file:
        for (assembly, original), translated in sorted(staged.items()):
            file.write(f"{assembly}\t{encode_tsv(original)}\t{encode_tsv(translated)}\n")
    scoped_output = output.with_name("runtime-scoped.tsv")
    scoped_source = Path(__file__).with_name("runtime-scoped-phrases.txt")
    with scoped_output.open("w", encoding="utf-8", newline="\n") as file:
        for row in scoped_source.read_text(encoding="utf-8-sig").splitlines():
            if not row or row.startswith("#"):
                continue
            assembly, type_name, method_name, original, translated, *occurrence = row.split("\t")
            if format_items(original) != format_items(translated):
                raise ValueError(f"Format placeholders changed for {original!r}")
            if translations.setdefault(original, translated) != translated:
                raise ValueError(f"Inconsistent translation for {original!r}")
            if files[assembly][original] == 0:
                raise ValueError(f"Literal missing in {assembly}: {original!r}")
            if occurrence and (len(occurrence) != 1 or not occurrence[0].isdecimal()):
                raise ValueError(f"Invalid occurrence for {original!r}")
            parts = [assembly, type_name, method_name, encode_tsv(original), encode_tsv(translated)]
            file.write("\t".join(parts + occurrence) + "\n")
    print(f"{len(staged)} translations across {len(files)} assemblies")
    for assembly, count in sorted(occurrences.items()):
        print(f"{assembly}: {count} matching literal instructions")


if __name__ == "__main__":
    main()
