# Makes emoji.json for the emoji picker from Unicode's own lists (packages unicode-emoji and unicode-cldr-annotations, Unicode-3.0).
# [{ "name": group, "all": [[emoji, name, other words, [five skin tones] or absent], ...] }, ...]
import json, re, sys
import xml.etree.ElementTree as xml

test, english, out = sys.argv[1:4]
words = {}
for a in xml.parse(english).getroot().iter("annotation"):
    if a.get("type") != "tts":
        words[a.get("cp")] = [w.strip() for w in a.text.split("|")]
short = {"Smileys & Emotion": "Smileys", "People & Body": "People", "Animals & Nature": "Nature", "Food & Drink": "Food", "Travel & Places": "Places", "Activities": "Activities", "Objects": "Objects", "Symbols": "Symbols", "Flags": "Flags"}
tone = re.compile("[\U0001F3FB-\U0001F3FF]")
groups, by = [], {}
for line in open(test, encoding="utf8"):
    if line.startswith("# group:"):
        name = line.split(":", 1)[1].strip()
        group = {"name": short[name], "all": []} if name in short else None
        if group:
            groups.append(group)
        continue
    m = re.match(r"^([0-9A-F ]+?)\s*; fully-qualified\s*# \S+ E[\d.]+ (.*)$", line)
    if not m or not group:
        continue
    sign, name = "".join(chr(int(c, 16)) for c in m[1].split()), m[2]
    bare = tone.sub("", sign).replace("\ufe0f", "")
    if tone.search(sign):
        if len(set(tone.findall(sign))) == 1 and bare in by and len(by[bare]) < 5:
            one = by[bare]
            if len(one) == 3:
                one.append([])
            if len(one[3]) < 5 and tone.findall(sign)[0] == chr(0x1F3FB + len(one[3])):
                one[3].append(sign)
        continue
    more = [w for w in words.get(sign.replace("\ufe0f", ""), []) if w not in name]
    by[bare] = entry = [sign, name.replace("flag: ", ""), " ".join(more)]
    group["all"].append(entry)
for g in groups:
    for e in g["all"]:
        if len(e) == 4 and len(e[3]) != 5:
            e.pop()
json.dump(groups, open(out, "w", encoding="utf8", newline="\n"), ensure_ascii=False, separators=(",", ":"))
print({g["name"]: len(g["all"]) for g in groups}, sum(len(e) == 4 for g in groups for e in g["all"]))
