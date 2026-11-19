#!/usr/bin/env python3
"""Check explicit locale bundles and interpolation inputs without dependencies.

This source audit complements Dart's implements/type checking and runtime tests.
It does not judge translation quality or replace device/accessibility testing.
"""

import argparse
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
LOCALES = ("ko", "en", "ja", "es", "pt_BR")
MEMBER = re.compile(
    r"^  (?:String|List<[^>\n]+>)\s+(?:get\s+)?"
    r"([a-zA-Z]\w*)\s*(\([^)]*\))?\s*(?:=>|\{)",
    re.MULTILINE,
)


def members(source):
    matches = list(MEMBER.finditer(source))
    return {
        match[1]: (
            match[2] or "",
            source[match.end(): matches[i + 1].start() if i + 1 < len(matches) else len(source)],
        )
        for i, match in enumerate(matches)
    }


def uses_input(body, value):
    # Dart interpolation can touch Korean/Japanese suffixes: `$count개`.
    return re.search(r"(?<![A-Za-z0-9_])" + re.escape(value) + r"(?![A-Za-z0-9_])", body)


def audit():
    issues, bundles = [], []
    roots = ("lib/l10n", "lib/features/mealtime/l10n", "lib/shared/l10n")
    for directory in roots:
        for reference in sorted((ROOT / directory / "en").glob("*.dart")):
            expected = members(reference.read_text())
            for locale in LOCALES:
                path = ROOT / directory / locale / reference.name
                name = str(path.relative_to(ROOT))
                if not path.exists():
                    issues.append(f"{name}: missing locale bundle")
                    continue
                source = path.read_text()
                actual = members(source)
                bundles.append({"file": name, "members": len(actual)})
                if not expected or set(actual) != set(expected):
                    issues.append(f"{name}: key mismatch: missing={sorted(set(expected) - set(actual))}, extra={sorted(set(actual) - set(expected))}")
                if not re.search(r"class \w+ implements \w+TextSet", source):
                    issues.append(f"{name}: locale must explicitly implement its text interface")
                if locale != "ko" and re.search(r"[가-힣]", source):
                    issues.append(f"{name}: unexpected Korean copy")
                if re.search(r"Yamyam Rider|냠냠 라이더|얌얌 라이더", source):
                    issues.append(f"{name}: obsolete app-level brand")
                for key, (parameters, body) in actual.items():
                    inputs = re.findall(r"\b(?:[A-Z]\w*|int|double|bool)\??\s+(\w+)", parameters)
                    reference_parameters = expected.get(key, ("", ""))[0]
                    reference_inputs = re.findall(r"\b(?:[A-Z]\w*|int|double|bool)\??\s+(\w+)", reference_parameters)
                    if inputs != reference_inputs:
                        issues.append(f"{name}:{key}: interpolation input mismatch")
                    reference_body = expected.get(key, ("", ""))[1]
                    for value in inputs:
                        if uses_input(reference_body, value) and not uses_input(body, value):
                            issues.append(f"{name}:{key}: missing interpolation input {value}")
    return {
        "scope": "P6-c source completeness; not native-language or P6-d acceptance",
        "locales": LOCALES,
        "bundles_checked": len(bundles),
        "members_checked": sum(bundle["members"] for bundle in bundles),
        "issues": issues,
        "bundles": bundles,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    result = audit()
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(f"Checked {result['bundles_checked']} bundles / {result['members_checked']} members")
    for issue in result["issues"]:
        print(issue)
    raise SystemExit(bool(result["issues"]))
