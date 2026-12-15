# Content Inventory (Phase 0 audit)

> Authoritative source of truth: [`MASTER_BUILD_PLAN.md`](MASTER_BUILD_PLAN.md).
> Audited on 2026-12-16 from branch `V2_Attempt` @ `e4c14ed` (the base of `BUILDING_WITH_CLAUDE`).
> This file is a read-only record. Nothing listed here was moved, renamed or modified.

## Summary

| Item | Count | Source |
|---|---|---|
| Lexicon entries | **61** | `KashirWords/Learning/Content/lexicon.json` |
| MP3 recordings | **61** (one per word, all present, none missing) | `KashirWords/SoundResource/<Category>/*.mp3` |
| Categories / units | **6** — vegetables (10), relations (6), numbers (20), fruits (10), colors (5), animals (10) | `curriculum.json` → course `kashmiri-basics` |
| Lessons | **12** (two per unit) | `curriculum.json` |
| Kashmiri-script written forms | **0** — every `kashmiriScript` is `null` | `lexicon.json` |
| Romanised forms | 61 (legacy, not yet reviewer-verified) | `lexicon.json` → `kashmiriRoman` |
| Visuals | 36 emoji, 20 numeral, 5 colour swatch — **no image files** | `lexicon.json` → `visual` |
| Other config | `features.json`, `economy.json`, `entitlements.json` | `KashirWords/Learning/Content/` |

All lesson `wordIds` resolve to lexicon entries. Every unit has `entitlement: "free"`.

## Content facts that affect the new platform

1. **No Kashmiri script yet.** The contract supports Perso-Arabic and Devanagari written forms
   (ADR-0004), but seed content ships roman-only. Script forms must be added by a verified human
   source through Studio — never generated.
2. **Romanised spellings are legacy.** They shipped in the released app but have no recorded
   transliteration convention. Seed them with `verificationStatus: "legacy"` so a reviewer can
   confirm each one in Studio.
3. **No images.** Visuals are emoji / numerals / colour values. Picture-based exercises must use
   these `visual` descriptors (or the iOS illustration code) until real image assets are uploaded.
4. **IDs are slugs** (`vegetables.brinjal`). The platform uses UUIDs; ADR-0003 derives them
   deterministically so backend and iOS agree without coordination.
5. **Entitlements reference subscription product IDs** (`com.KashmiriWords.plus.*`). Subscriptions
   stay disabled (`features.json`) until the child-privacy review in master plan §9.
6. **Legacy code**: the UIKit app (`MainViewController`, storyboards, `Data.swift`,
   `Constant.swift`, `SoundModel.swift`) still lives beside the SwiftUI `Learning/` code.
   It must be preserved until the iOS stream proves it is unused.
7. Build settings today: `SWIFT_VERSION = 5.0`, deployment targets 13.1 (project) and 17.0
   (app target), bundle ID `com.KashmiriWords`. Swift 6 language mode is an iOS-stream milestone.

## Lessons

| Unit | Unit title | Lesson ID | Lesson title | Words | exerciseCount |
|---|---|---|---|---|---|
| vegetables | Vegetables | `vegetables-1` | In the garden | 5 | 6 |
| vegetables | Vegetables | `vegetables-2` | More vegetables | 5 | 6 |
| relations | Family | `relations-1` | My family | 3 | 5 |
| relations | Family | `relations-2` | More family | 3 | 5 |
| numbers | Numbers | `numbers-1` | Count to ten | 10 | 8 |
| numbers | Numbers | `numbers-2` | Eleven to twenty | 10 | 8 |
| fruits | Fruits | `fruits-1` | Fruit basket | 5 | 6 |
| fruits | Fruits | `fruits-2` | More fruit | 5 | 6 |
| colors | Colors | `colors-1` | Bright colors | 3 | 4 |
| colors | Colors | `colors-2` | More colors | 2 | 4 |
| animals | Animals | `animals-1` | Animal friends | 5 | 6 |
| animals | Animals | `animals-2` | More animals | 5 | 6 |

## Words and audio mappings

Byte sizes and SHA-256 prefixes let both the iOS and backend streams prove that the seed
migration preserved every recording exactly.

| # | Legacy ID | English | Roman (legacy) | Visual | Lesson | Audio file | Bytes | SHA-256 (first 12) |
|---|---|---|---|---|---|---|---|---|
| 1 | `vegetables.brinjal` | Brinjal | Vaangan | emoji:🍆 | vegetables-1 | `SoundResource/Vegetables/brinjal.mp3` | 27376 | `bad3d7e0cf8d` |
| 2 | `vegetables.capsicum` | Capsicum | Shimla Marchivangun | emoji:🫑 | vegetables-1 | `SoundResource/Vegetables/capsicum.mp3` | 45092 | `b8d783bae148` |
| 3 | `vegetables.carrot` | Carrot | Gaazri | emoji:🥕 | vegetables-1 | `SoundResource/Vegetables/carrot.mp3` | 27819 | `026f81563fc7` |
| 4 | `vegetables.cucumber` | Cucumber | Laier | emoji:🥒 | vegetables-1 | `SoundResource/Vegetables/cucumber.mp3` | 46263 | `bddbf3eaddcf` |
| 5 | `vegetables.onion` | Onion | Gandi | emoji:🧅 | vegetables-1 | `SoundResource/Vegetables/onion.mp3` | 27812 | `e3445715c0e0` |
| 6 | `vegetables.peas` | Peas | Mattar | emoji:🟢 | vegetables-2 | `SoundResource/Vegetables/peas.mp3` | 27812 | `25399240b1ea` |
| 7 | `vegetables.potato` | Potato | Aaelvi | emoji:🥔 | vegetables-2 | `SoundResource/Vegetables/potato.mp3` | 28964 | `93005e40d44d` |
| 8 | `vegetables.spinach` | Spinach | Paalak | emoji:🥬 | vegetables-2 | `SoundResource/Vegetables/spinach.mp3` | 27299 | `1d3580a8ac85` |
| 9 | `vegetables.tomato` | Tomato | Ruvaangan | emoji:🍅 | vegetables-2 | `SoundResource/Vegetables/tomato.mp3` | 30923 | `21bade902f47` |
| 10 | `vegetables.turnip` | Turnip | Goagji | emoji:🟡 | vegetables-2 | `SoundResource/Vegetables/turnip.mp3` | 27845 | `a88ff6b0cfdc` |
| 11 | `relations.brother` | Brother | Boi | emoji:👦 | relations-1 | `SoundResource/Relations/brother.mp3` | 36488 | `a800e06bf178` |
| 12 | `relations.father` | Father | Moul | emoji:👨 | relations-1 | `SoundResource/Relations/father.mp3` | 35901 | `2cb1870accfc` |
| 13 | `relations.grandfather` | Grandfather | Bidibab | emoji:👴 | relations-1 | `SoundResource/Relations/grandfather.mp3` | 22121 | `0711dee80482` |
| 14 | `relations.grandmother` | Grandmother | Nain | emoji:👵 | relations-2 | `SoundResource/Relations/grandmother.mp3` | 27845 | `14923e1a7abd` |
| 15 | `relations.mother` | Mother | Moaj | emoji:👩 | relations-2 | `SoundResource/Relations/mother.mp3` | 32996 | `3f4312c2b3d0` |
| 16 | `relations.sister` | Sister | Beni | emoji:👧 | relations-2 | `SoundResource/Relations/sister.mp3` | 33028 | `4e0815a9faee` |
| 17 | `colors.black` | Black | Kruhun | color:#1A1A1A | colors-1 | `SoundResource/Colors/black.mp3` | 33033 | `97335504e506` |
| 18 | `colors.blonde` | Blonde | Kaachur | color:#E2B657 | colors-1 | `SoundResource/Colors/blonde.mp3` | 31874 | `5152730d818e` |
| 19 | `colors.green` | Green | Sabz | color:#2F7D4A | colors-1 | `SoundResource/Colors/green.mp3` | 34792 | `c2bac7d2a4a3` |
| 20 | `colors.red` | Red | Vozul | color:#C0392B | colors-2 | `SoundResource/Colors/red.mp3` | 33629 | `b8a29087a6ff` |
| 21 | `colors.white` | White | Safaied | color:#F4F6F8 | colors-2 | `SoundResource/Colors/white.mp3` | 30176 | `39c96fecaa8b` |
| 22 | `numbers.one` | One | Akh | numeral:1 | numbers-1 | `SoundResource/Numbers/one.mp3` | 27314 | `eaef85756a6a` |
| 23 | `numbers.two` | Two | Zi | numeral:2 | numbers-1 | `SoundResource/Numbers/two.mp3` | 26157 | `4db30d9f803b` |
| 24 | `numbers.three` | Three | Trei | numeral:3 | numbers-1 | `SoundResource/Numbers/three.mp3` | 30717 | `2301e2ff8f25` |
| 25 | `numbers.four` | Four | Chour | numeral:4 | numbers-1 | `SoundResource/Numbers/four.mp3` | 28964 | `cf45d83b03e4` |
| 26 | `numbers.five` | Five | Paanch | numeral:5 | numbers-1 | `SoundResource/Numbers/five.mp3` | 22073 | `cdf08e34d221` |
| 27 | `numbers.six` | Six | Shei | numeral:6 | numbers-1 | `SoundResource/Numbers/six.mp3` | 24385 | `c09dc94c80b8` |
| 28 | `numbers.seven` | Seven | Sath | numeral:7 | numbers-1 | `SoundResource/Numbers/seven.mp3` | 24356 | `28cb6e33f441` |
| 29 | `numbers.eight` | Eight | Aeeth | numeral:8 | numbers-1 | `SoundResource/Numbers/eight.mp3` | 28964 | `96d2caecf6b7` |
| 30 | `numbers.nine` | Nine | Nav | numeral:9 | numbers-1 | `SoundResource/Numbers/nine.mp3` | 27272 | `402968b8338a` |
| 31 | `numbers.ten` | Ten | Dah | numeral:10 | numbers-1 | `SoundResource/Numbers/ten.mp3` | 23220 | `7b0da86b32cd` |
| 32 | `numbers.eleven` | Eleven | Kah | numeral:11 | numbers-2 | `SoundResource/Numbers/eleven.mp3` | 27282 | `ccd2b7108a59` |
| 33 | `numbers.twelve` | Twelve | Bah | numeral:12 | numbers-2 | `SoundResource/Numbers/twelve.mp3` | 35932 | `71493606940e` |
| 34 | `numbers.thirteen` | Thirteen | Truva | numeral:13 | numbers-2 | `SoundResource/Numbers/thirteen.mp3` | 32996 | `d132389642d1` |
| 35 | `numbers.fourteen` | Fourteen | Choddah | numeral:14 | numbers-2 | `SoundResource/Numbers/fourteen.mp3` | 35952 | `7e049ba93237` |
| 36 | `numbers.fifteen` | Fifteen | Pandah | numeral:15 | numbers-2 | `SoundResource/Numbers/fifteen.mp3` | 35920 | `0f9a4c1aa1fd` |
| 37 | `numbers.sixteen` | Sixteen | Shurah | numeral:16 | numbers-2 | `SoundResource/Numbers/sixteen.mp3` | 31906 | `5fc974ba9e94` |
| 38 | `numbers.seventeen` | Seventeen | Sadah | numeral:17 | numbers-2 | `SoundResource/Numbers/seventeen.mp3` | 43412 | `61dad81f422a` |
| 39 | `numbers.eighteen` | Eighteen | Ardah | numeral:18 | numbers-2 | `SoundResource/Numbers/eighteen.mp3` | 36505 | `87f3cc0e8bc3` |
| 40 | `numbers.nineteen` | Nineteen | Kunwuh | numeral:19 | numbers-2 | `SoundResource/Numbers/nineteen.mp3` | 27261 | `161ec9bf5bd9` |
| 41 | `numbers.twenty` | Twenty | Wuh | numeral:20 | numbers-2 | `SoundResource/Numbers/twenty.mp3` | 23240 | `88f9229e7aa3` |
| 42 | `fruits.apple` | Apple | Chount | emoji:🍎 | fruits-1 | `SoundResource/Fruits/apple.mp3` | 33049 | `dfcdf52f3de8` |
| 43 | `fruits.banana` | Banana | Keal | emoji:🍌 | fruits-1 | `SoundResource/Fruits/banana.mp3` | 29005 | `3557f5eadb43` |
| 44 | `fruits.grapes` | Grapes | Dachh | emoji:🍇 | fruits-1 | `SoundResource/Fruits/grapes.mp3` | 27865 | `7e77a226f966` |
| 45 | `fruits.mango` | Mango | Ambb | emoji:🥭 | fruits-1 | `SoundResource/Fruits/mango.mp3` | 29102 | `7f737e4c9f05` |
| 46 | `fruits.melon` | Melon | Kharbuz | emoji:🍈 | fruits-1 | `SoundResource/Fruits/melon.mp3` | 27258 | `424532e21a63` |
| 47 | `fruits.orange` | Orange | Sangtar | emoji:🍊 | fruits-2 | `SoundResource/Fruits/orange.mp3` | 33052 | `8d69bfa1c101` |
| 48 | `fruits.pear` | Pear | Tang | emoji:🍐 | fruits-2 | `SoundResource/Fruits/pear.mp3` | 30692 | `1e537efc8d6a` |
| 49 | `fruits.plum` | Plum | Aeer | emoji:🟣 | fruits-2 | `SoundResource/Fruits/plum.mp3` | 33605 | `06923f8d8ecf` |
| 50 | `fruits.pomegranade` | Pomegranade | Daen | emoji:🔴 | fruits-2 | `SoundResource/Fruits/pomegranade.mp3` | 34775 | `999a6545a5cd` |
| 51 | `fruits.watermelon` | Watermelon | Hendwend | emoji:🍉 | fruits-2 | `SoundResource/Fruits/watermelon.mp3` | 27870 | `968f78f0f028` |
| 52 | `animals.bear` | Bear | Haput | emoji:🐻 | animals-1 | `SoundResource/Animals/bear.mp3` | 30116 | `d3642690c10c` |
| 53 | `animals.cat` | Cat | Beair | emoji:🐱 | animals-1 | `SoundResource/Animals/cat.mp3` | 27286 | `e3f535c06685` |
| 54 | `animals.cow` | Cow | Gaw | emoji:🐄 | animals-1 | `SoundResource/Animals/cow.mp3` | 30155 | `af789d26a88f` |
| 55 | `animals.dog` | Dog | Hoon | emoji:🐕 | animals-1 | `SoundResource/Animals/dog.mp3` | 44532 | `c1e8367e5f82` |
| 56 | `animals.horse` | Horse | Gur | emoji:🐴 | animals-1 | `SoundResource/Animals/horse.mp3` | 24932 | `7e2db46be440` |
| 57 | `animals.monkey` | Monkey | Ponz | emoji:🐵 | animals-2 | `SoundResource/Animals/monkey.mp3` | 33600 | `397dd1806838` |
| 58 | `animals.rabbit` | Rabbit | Khargosh | emoji:🐰 | animals-2 | `SoundResource/Animals/rabbit.mp3` | 39374 | `5273cd8c3691` |
| 59 | `animals.rat` | Rat | Gagur | emoji:🐭 | animals-2 | `SoundResource/Animals/rat.mp3` | 36511 | `d06d073a94b7` |
| 60 | `animals.tiger` | Tiger | Sehh | emoji:🐯 | animals-2 | `SoundResource/Animals/tiger.mp3` | 30744 | `860e5ef3aded` |
| 61 | `animals.wolf` | Wolf | Shaal | emoji:🐺 | animals-2 | `SoundResource/Animals/wolf.mp3` | 31844 | `64f9328a4039` |
