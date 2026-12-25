#!/usr/bin/env python3
"""Owner: Backend stream. Generates the canonical seed package in contracts/seed/ (ADR-0003).

    python3 scripts/seed/generate.py            # write contracts/seed/
    python3 scripts/seed/generate.py --check    # fail if contracts/seed/ is out of date

Reads the released app's content (lexicon.json, curriculum.json, economy.json, features.json,
entitlements.json and the MP3s) and never changes it. Every word, title and number in the output is
copied from those files; nothing is translated, transliterated or invented. The output is
deterministic: the same input always gives the same bytes. Standard library only.
"""
import hashlib
import json
import pathlib
import sys
import uuid

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "contracts" / "seed"
NAMESPACE = uuid.UUID("90626f4a-f67a-45bd-aac6-bec0b6a517c2")  # ADR-0003
# Fixed so that the output is reproducible: the date of the content audit (CONTENT_INVENTORY.md).
SEED_DATE = "2026-12-16T00:00:00Z"
EXPECTED = {"words": 61, "categories": 6, "lessons": 12, "assets": 61}


def seed_id(kind, legacy_key):
    return str(uuid.uuid5(NAMESPACE, f"{kind}:{legacy_key}"))


def app_root():
    # The iOS stream moves the app to apps/ios (iOS M0); support both layouts.
    for candidate in ("apps/ios/KashirWords", "KashirWords"):
        root = ROOT / candidate
        if (root / "SoundResource").is_dir() and find(root, "lexicon.json"):
            return root
    sys.exit("Legacy content not found")


def find(root, name):
    return next(iter(sorted(root.glob(f"**/{name}"))), None)


def exercise_steps(count):
    """Legacy lessons have only `exerciseCount`; the released app chose the question types itself,
    alternating listening with recognising the picture. The steps keep the exact total (clients add
    up questionCount), and leave choices and mode to the client as before."""
    steps = [("listenAndIdentify", count - count // 2), ("pictureRecognition", count // 2)]
    return [{"type": t, "questionCount": n, "difficulty": "beginner", "config": {}} for t, n in steps if n > 0]


def build():
    app = app_root()
    load = lambda name: json.loads(find(app, name).read_text(encoding="utf-8"))
    lexicon, curriculum = load("lexicon.json")["words"], load("curriculum.json")
    economy, features, entitlements = load("economy.json"), load("features.json"), load("entitlements.json")
    course, = curriculum["courses"]

    words, assets, recordings = [], [], []
    for entry in lexicon:
        assert entry["kashmiriScript"] is None, "The legacy lexicon has no script forms"
        data = (app / entry["audio"]).read_bytes()
        sha256, asset_id = hashlib.sha256(data).hexdigest(), seed_id("asset", entry["audio"])
        words.append({
            "id": seed_id("word", entry["id"]), "legacyKey": entry["id"], "schemaVersion": 1, "status": "published",
            "writtenForms": [{"script": "Latn", "value": entry["kashmiriRoman"], "verificationStatus": "legacy"}],
            "translations": [{"language": "en", "value": entry["english"]}],
            "notes": None, "categoryIds": [seed_id("category", entry["category"])], "audioAssetId": asset_id,
            "imageAssetIds": [], "primaryImageAssetId": None, "visual": entry["visual"], "revision": 1, "updatedAt": SEED_DATE,
        })
        assets.append({
            "id": asset_id, "kind": "audio", "mimeType": "audio/mpeg", "byteSize": len(data), "sha256": sha256, "version": 1,
            "replacesAssetId": None, "originalFilename": pathlib.PurePosixPath(entry["audio"]).name, "durationMs": None, "width": None,
            "height": None, "altText": None, "status": "ready", "deliveryUrl": None, "failureReasons": [], "createdAt": SEED_DATE,
        })
        recordings.append({"assetId": asset_id, "legacyPath": entry["audio"], "byteSize": len(data), "sha256": sha256})

    categories, units, lessons = [], [], []
    for index, unit in enumerate(course["units"]):
        category_id = seed_id("category", unit["id"])
        categories.append({
            "id": category_id, "legacyKey": unit["id"], "title": unit["title"], "description": None, "themeKey": None,
            "illustrationAssetId": None, "sortOrder": index, "status": "published", "revision": 1,
        })
        units.append({
            "id": seed_id("unit", unit["id"]), "legacyKey": unit["id"], "title": unit["title"], "categoryId": category_id,
            "locationKey": None, "lessonIds": [seed_id("lesson", l["id"]) for l in unit["lessons"]], "sortOrder": index,
        })
        for lesson in unit["lessons"]:
            lessons.append({
                "id": seed_id("lesson", lesson["id"]), "legacyKey": lesson["id"], "title": lesson["title"], "categoryId": category_id,
                "wordIds": [seed_id("word", w) for w in lesson["wordIds"]], "exerciseSequence": exercise_steps(lesson["exerciseCount"]),
                "rewardConfigurationId": None, "entitlement": unit["entitlement"], "status": "published", "revision": 1, "updatedAt": SEED_DATE,
            })

    package = {
        "version": 1, "schemaVersion": 1, "publishedAt": SEED_DATE, "words": words, "categories": categories,
        "learningPaths": [{
            "id": seed_id("course", course["id"]), "legacyKey": course["id"], "title": course["title"], "units": units,
            "status": "published", "revision": 1,
        }],
        "lessons": lessons,
        "rewardConfigurations": [{"id": seed_id("rewardConfiguration", "default"), "key": "default", **economy}],
        "assets": assets, "features": features, "entitlements": entitlement_configuration(entitlements),
    }
    for key, expected in EXPECTED.items():
        assert len(package[key]) == expected, f"{key}: {len(package[key])}, expected {expected}"
    known = {w["id"] for w in words}
    assert all(set(l["wordIds"]) <= known for l in lessons), "A lesson refers to an unknown word"
    ids = [e["id"] for key in ("words", "categories", "lessons", "assets", "learningPaths") for e in package[key]] + [u["id"] for u in units]
    assert len(ids) == len(set(ids)), "IDs are not unique"
    return {"content-package.json": package, "recordings.json": {"recordings": recordings}}


def entitlement_configuration(legacy):
    products = {"free": [], "plus": []}
    for product in legacy["products"]:
        products[product["entitlement"]].append({"productId": product["id"], "displayName": product["displayName"]})
    return {"entitlements": [{"key": key, "products": items} for key, items in products.items()]}


def main():
    stale = []
    for name, content in build().items():
        text = json.dumps(content, ensure_ascii=False, indent=2) + "\n"
        path = OUT / name
        if "--check" in sys.argv[1:]:
            if not path.is_file() or path.read_text(encoding="utf-8") != text:
                stale.append(name)
        else:
            OUT.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
            print(f"wrote {path.relative_to(ROOT)}")
    if stale:
        sys.exit(f"contracts/seed is out of date: {', '.join(stale)}. Run scripts/seed/generate.py")


if __name__ == "__main__":
    main()
