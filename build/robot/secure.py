#!/usr/bin/env python3
"""Which versions repair a security hole, and how bad it was:  secure.py ARCHIVE DAY LASTDAY FOLDER [LASTFOLDER]
Writes FOLDER/fixes, lines for the day of tonight ("fix LEVEL PACKAGE VERSION": whoever has an older one has the hole), and
FOLDER/secure.json, what the next night wants to know. Only what Arch of DAY really brings is named.
  critical   used in attacks already, or called critical by those who make the program
  important  called high
  some       everything else
It says in one line what it found, and names the lists that did not answer. For those, what was known last time stays."""
import concurrent.futures, functools, gzip, http.client, io, json, os, re, subprocess, sys, tarfile, threading, time, urllib.request

LEVELS = ["some", "important", "critical"]
RATED = {"CRITICAL": 2, "HIGH": 1}
MOST, LONGEST = 600, 240  # records of single holes looked at in one night, and seconds for it. The next night goes on from there
# What Debian or Alpine call it, and what Arch does. The rest has the same name.
NAMES = {
    "gnutls28": "gnutls", "network-manager": "networkmanager", "sqlite3": "sqlite", "wpa": "wpa_supplicant", "policykit-1": "polkit",
    "webkit2gtk": "webkit2gtk-4.1 webkitgtk-6.0", "freetype": "freetype2", "glib2.0": "glib2", "glib": "glib2", "gtk+3.0": "gtk3", "gtk+2.0": "gtk2",
    "tiff": "libtiff", "xz-utils": "xz", "libpng1.6": "libpng", "pango1.0": "pango", "libgcrypt20": "libgcrypt", "gnupg2": "gnupg",
    "libcap2": "libcap", "bind9": "bind", "grub2": "grub", "xwayland": "xorg-xwayland", "xorg-server": "xorg-server", "libzstd": "zstd",
    "gst-plugins-base1.0": "gstreamer", "gst-plugins-good1.0": "gstreamer", "gst-plugins-bad1.0": "gstreamer", "gst-plugins-ugly1.0": "gstreamer", "gst-libav1.0": "gstreamer", "gstreamer1.0": "gstreamer",
    "intel-microcode": "intel-ucode", "amd64-microcode": "amd-ucode", "firmware-nonfree": "linux-firmware", "nvidia-graphics-drivers": "nvidia-utils nvidia-open",
    "libarchive": "libarchive", "e2fsprogs": "e2fsprogs", "lua5.4": "lua", "7zip": "7zip", "fuse3": "fuse3", "openjpeg2": "openjpeg2", "openjpeg": "openjpeg2",
    "libxml2": "libxml2", "python3": "python", "python3.14": "python", "python3.15": "python", "expat": "expat", "bash": "bash", "libsoup3": "libsoup3", "shadow": "shadow", "openssl": "openssl",
    "qt6-base": "qt6-base", "qtbase-opensource-src": "qt5-base", "qt6-webengine": "qt6-webengine", "linux-pam": "pam", "krb5": "krb5", "imagemagick": "imagemagick", "libx11": "libx11", "ppp": "ppp",
    "mozjs140": "js140", "mozjs128": "js128", "poppler": "poppler", "mbedtls": "mbedtls", "db5.3": "db5.3", "hplip": "hplip", "cups-filters": "cups-filters", "cups-browsed": "cups-browsed",
}


def get(address, seconds=120):
    for last in (False, False, True):  # the last time as it is: a server may fail only at packing it
        ask = urllib.request.Request(address, headers={"User-Agent": "night-robot", "Accept-Encoding": "identity" if last else "gzip"})
        try:
            with urllib.request.urlopen(ask, timeout=seconds) as answer:
                said = answer.read()
                return gzip.decompress(said) if answer.headers.get("Content-Encoding") == "gzip" else said
        except Exception as wrong:
            if last or getattr(wrong, "code", 0) == 404:
                raise


@functools.lru_cache(None)
def older(a, b):
    return int(subprocess.run(["vercmp", a, b], capture_output=True, text=True, check=True).stdout) < 0


def arch(archive, day):
    """{package: [version, the name it is made under]}. Lists that are here already (GLOS_LISTS) are not fetched again."""
    found, kept = {}, os.environ.get("GLOS_LISTS", "/nowhere") + "/" + day.replace("/", "")

    def fetch(repo):
        if os.path.exists(f"{kept}/{repo}.db"):
            with open(f"{kept}/{repo}.db", "rb") as file:
                return file.read()
        return get(f"{archive}/{day}/{repo}/os/x86_64/{repo}.db", 300)

    repos = ("multilib", "extra", "core")
    with concurrent.futures.ThreadPoolExecutor(3) as hands:
        for said in hands.map(fetch, repos):
            with tarfile.open(fileobj=io.BytesIO(said)) as box:
                for part in box:
                    if part.name.endswith("/desc"):
                        lines = box.extractfile(part).read().decode().split("\n")
                        word = lambda w: lines[lines.index(w) + 1] if w in lines else ""
                        found[word("%NAME%")] = [word("%VERSION%"), word("%BASE%") or word("%NAME%")]
    return found


def upstream(version):
    """1:26.0+dfsg-3 or 26.0-r2: 26.0"""
    return re.split(r"[~+]", re.sub(r"-[^-]*$", "", version.split(":", 1)[-1]))[0].replace("_p", "p")


def main():
    archive, day, last_day, folder = sys.argv[1:5]
    before = {}
    if len(sys.argv) > 5 and os.path.exists(sys.argv[5] + "/secure.json"):
        with open(sys.argv[5] + "/secure.json", encoding="utf8") as file:
            before = json.load(file)
    now = arch(archive, day)
    # The oldest GlOS there is. What was repaired before it is of no interest.
    base = before.get("base") or {name: version for name, (version, _) in arch(archive, last_day).items()}
    levels, silent = before.get("levels", {}), []
    made = {}
    for name, (version, under) in now.items():
        made.setdefault(under, []).append(name)
    fixes = {}  # (package, level): the newest version that repairs something that bad

    def fits(name, fixed):
        """The version as Arch writes it, if it is between the oldest GlOS and tonight."""
        version = now[name][0]
        if ":" not in fixed and ":" in version:
            fixed = version.split(":")[0] + ":" + fixed
        if ".p" in version:
            fixed = re.sub(r"(\d)p(\d)", r"\1.p\2", fixed)
        was = base.get(name)
        return fixed if was and was != version and re.fullmatch(r"[A-Za-z0-9.:_+-]{1,60}", fixed) and older(was, fixed) and not older(version, fixed) else None

    def fix(name, fixed, level):
        if (name, level) not in fixes or older(fixes[name, level], fixed):
            fixes[name, level] = fixed

    def ask(what, address):
        try:
            return get(address)
        except Exception:
            silent.append(what)

    lists = {
        "Debian": "https://security-tracker.debian.org/tracker/data/json", "Arch": "https://security.archlinux.org/issues/all.json",
        "Alpine": "https://secdb.alpinelinux.org/edge/main.json", "Alpine's other list": "https://secdb.alpinelinux.org/edge/community.json",
        "Mozilla": "https://www.mozilla.org/en-US/security/known-vulnerabilities/firefox/",
        "CISA": "https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json",
    }
    with concurrent.futures.ThreadPoolExecutor(6) as hands:
        said = dict(zip(lists, hands.map(lambda x: ask(*x), lists.items())))

    def part(what, read):
        """A list that is written in another way tomorrow is like one that does not answer."""
        if said[what]:
            try:
                return read(said[what])
            except Exception as wrong:
                silent.append(f"{what} ({type(wrong).__name__})")

    holes = {}  # hole: {(package, fixed)}

    def hole(name, fixed, ids):
        for package in {p for under in NAMES.get(name, name).split() for p in made.get(under, [])}:
            at = fits(package, fixed)
            if at:
                for one in ids:
                    if re.fullmatch(r"CVE-20\d\d-\d{4,7}", one):
                        holes.setdefault(one, set()).add((package, at))

    def debian(text):
        for name, all_of in json.loads(text).items():
            if name == "firefox":  # Mozilla says it better
                continue
            for one, about in all_of.items():
                here = about.get("releases", {}).get("sid", {})
                if here.get("status") == "resolved" and here.get("urgency") != "unimportant" and here.get("fixed_version", "0") != "0":
                    hole(name, upstream(here["fixed_version"]), [one])

    def alpine(text):
        for entry in json.loads(text)["packages"]:
            if entry["pkg"]["name"] == "firefox":
                continue
            for fixed, ids in entry["pkg"]["secfixes"].items():
                if fixed != "0":
                    hole(entry["pkg"]["name"], upstream(fixed), [i.split()[0] for i in ids if i])

    def arch_says(text):
        for entry in json.loads(text):
            if entry["status"] == "Fixed" and entry["fixed"]:
                for name in entry["packages"]:
                    at = name in now and fits(name, entry["fixed"])
                    if at:
                        fix(name, at, {"Critical": 2, "High": 1}.get(entry["severity"], 0))

    def mozilla(text):
        found = re.findall(r'data=version="firefox([\d.]+)">\s*<span class="level (\w+)"', text.decode())
        if not found:
            raise ValueError
        for fixed, level in found:
            for name in made.get("firefox", []):
                at = fits(name, fixed)
                if at:
                    fix(name, at, {"critical": 2, "high": 1}.get(level, 0))

    attacked = {}
    part("CISA", lambda text: attacked.update({v["cveID"]: v["vendorProject"] for v in json.loads(text)["vulnerabilities"]}))
    part("Debian", debian)
    part("Alpine", alpine)
    part("Alpine's other list", alpine)
    part("Arch", arch_says)
    part("Mozilla", mozilla)

    # ---- How bad is each? The record of the hole says so.
    hand, end = threading.local(), time.monotonic() + LONGEST

    def record(one):
        """Nothing when there is none. Each hand keeps its connection: opening one can take longer than many records."""
        _, year, number = one.split("-")
        for _ in range(5):
            if time.monotonic() > end:
                break
            try:
                if not getattr(hand, "line", None):
                    hand.line = http.client.HTTPSConnection("raw.githubusercontent.com", timeout=5)
                hand.line.request("GET", f"/CVEProject/cvelistV5/main/cves/{year}/{number[:-3]}xxx/{one}.json", headers={"User-Agent": "night-robot"})
                answer = hand.line.getresponse()
                said = answer.read()
                if answer.status == 404:
                    return None
                if answer.status == 200:
                    return json.loads(said)["containers"]
                time.sleep(1)
            except (OSError, http.client.HTTPException):
                hand.line = None
        raise TimeoutError

    def rated(parts):
        worst = None
        for metric in (m for p in parts for m in p.get("metrics") or []):
            for kind, value in metric.items():
                if kind.startswith("cvss") and isinstance(value, dict) and value.get("baseSeverity"):
                    worst = max(worst or 0, RATED.get(value["baseSeverity"].upper(), 0))
        return worst

    def level(one):
        try:
            about = record(one)
        except Exception:
            return "silent"
        if not about:
            return None
        others = about.get("adp") or []
        for metric in (m for p in others for m in p.get("metrics") or []):
            what = metric.get("other") or {}
            if what.get("type") == "kev" or {"Exploitation": "active"} in (what.get("content") or {}).get("options", []):
                return 2
        makers = rated([about.get("cna") or {}])
        # A stranger's guess alone never makes it critical.
        return makers if makers is not None else None if rated(others) is None else min(1, rated(others))

    # Linux names hundreds of holes a month without saying how bad they are. Only those used in attacks stand out.
    quiet = {one for one, where in holes.items() if all(now[name][1].startswith("linux") for name, _ in where)}
    wanted = [one for one in sorted(holes, reverse=True) if one not in quiet and one not in attacked and one not in levels][:MOST]
    with concurrent.futures.ThreadPoolExecutor(12) as hands:
        for one, worst in zip(wanted, hands.map(level, wanted)):
            if worst == "silent":
                if "the records of holes" not in silent:
                    silent.append("the records of holes")
            elif worst is not None:
                levels[one] = worst
    for one, where in holes.items():
        for name, fixed in where:
            fix(name, fixed, 2 if one in attacked else levels.get(one, 0))

    # ---- Holes of Linux used in attacks: the record knows where each line of versions was repaired, the other lists only the newest.
    recent = sorted((one for one, who in attacked.items() if who == "Linux"), reverse=True)[:25]
    kernels = [name for name in ("linux", "linux-lts", "linux-zen", "linux-hardened") if name in now]
    for one in recent if any(base.get(k) != now[k][0] for k in kernels) else []:
        try:
            lines = [v for a in record(one)["cna"]["affected"] for v in a.get("versions", []) if v.get("status") == "unaffected" and v.get("lessThanOrEqual")]
        except Exception:
            continue
        for name in kernels:
            mine = ".".join(re.split(r"[.-]", now[name][0])[:2])
            for v in lines:
                if v["lessThanOrEqual"] == mine + ".*":
                    at = fits(name, v["version"])
                    if at:
                        fix(name, at, 2)

    # ---- What was known last time stays: it is still true, and a list may be silent tonight.
    for name, worst, fixed in before.get("fixes", []):
        if name in now and not older(now[name][0], fixed):
            fix(name, fixed, worst)
    result = sorted(([name, worst, fixed] for (name, worst), fixed in fixes.items()), key=lambda f: (-f[1], f[0]))
    # A smaller one says nothing when a worse one was repaired just as late.
    result = [f for f in result if not any(g[0] == f[0] and g[1] > f[1] and not older(g[2], f[2]) for g in result)]
    with open(folder + "/fixes", "w", encoding="utf8") as file:
        file.writelines(f"fix {LEVELS[worst]} {name} {fixed}\n" for name, worst, fixed in result)
    with open(folder + "/secure.json", "w", encoding="utf8") as file:
        json.dump({"base": base, "levels": {k: v for k, v in levels.items() if k in holes}, "fixes": result}, file, separators=(",", ":"))
    count = [sum(1 for f in result if f[1] == n) for n in (2, 1, 0)]
    print(f"Security: {count[0]} packages repair something critical, {count[1]} something important, {count[2]} something smaller" + (". No answer from " + ", ".join(silent) if silent else ""))


main()
