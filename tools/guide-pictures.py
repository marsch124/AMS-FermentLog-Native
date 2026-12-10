#!/usr/bin/env python3
"""Makes the pictures of Settings > How it works (6.9).

Every picture is the real screen with the INVENTED sample data (-uiTesting -sample, App/Sources/SampleData.swift) and the
app's DEBUG picture switches (App/Sources/PictureArgs.swift) - never real data. Each look is a fresh start of the app, by
day and then by night; each is cut to the part the guide shows and saved as App/Resources/Guide/guide-<name>-day.jpg /
-night.jpg at 2 pixels a point (GuideImages.pixelsPerPoint).

    1. Use only YOUR simulator (other conversations use theirs), booted, with a Debug build installed:
         xcrun simctl install <id> <build>/AMS FermentLog.app
    2. python3 tools/guide-pictures.py shoot <simulator id> <raw folder> [raw name ...]
    3. python3 tools/guide-pictures.py cut <raw folder> [name ...]
Look at every picture before you ship it; when a screen changed, move its circles (GuideMark in GuideContent.swift) too.
"""
import os, subprocess, sys, time
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "App", "Resources", "Guide")
BUNDLE = "com.schabbauer.AMSFermentLog"
PPP = 2
CAB, BEET, KRAUT, BAKE = "b_sample_cabbage", "b_sample_beets", "r_sample_sauerkraut", "k_sample_1"

# raw name: the launch switches (on top of -uiTesting -sample).
RAW = {
    "jars":      "-part:jars",
    "newjar":    "-part:jars -open:jarNew",
    "jar":       f"-part:jars -open:jar:{CAB}",
    "jar2":      f"-part:jars -open:jar:{CAB} -scrollDown:620",
    "jar3":      f"-part:jars -open:jar:{CAB} -scrollDown:1240",
    "recipe":    f"-part:recipes -open:recipe:{KRAUT}",
    "bakes":     "-part:bakes",
    "insights":  "-part:insights -insights:ferments -charts",
    "search":    "-part:search -search:cab",
    "settings":  "-part:settings",
    "settings2": "-part:settings -scrollDown:700",
    "settings3": "-part:settings -scrollDown:1400",
    "settings4":  "-part:settings -scrollDown:2000",
    "settings5":  "-part:settings -scrollDown:2700",
    "settings6":  "-part:settings -scrollDown:3400",
    "lists":     "-part:settings -open:manageLists",
    "safety":    "-part:settings -open:safetyCopies",
    # 7.0
    "saltcalc":  "-part:jars -open:jarNew -scrollDown:700",
    "jarsafety": f"-lineSamplePhotos -part:jars -open:jar:{CAB} -scrollDown:2400",
    "safecheck": f"-part:jars -open:jar:{CAB} -sheetSafety",
    "flip":      f"-lineSamplePhotos -part:jars -open:jar:{CAB} -scrollDown:330",
    "serving":   "-part:jars -sheetServing",
    # 7.3
    "logbar":    f"-lineSamplePhotos -part:jars -open:jar:{CAB}",
    "friend":    "-lineSamplePhotos -friendRecipe -part:recipes -open:recipe:r_sample_friend",
    "friend2":   "-lineSamplePhotos -friendRecipe -part:recipes -open:recipe:r_sample_friend -scrollDown:700",
}

# name: (raw name, cut-out in points of the whole screen: left, top, right, bottom). A phone screen is 393 x 852 points.
CUTS = {
    "basics":      ("jars", (0, 50, 393, 852)),
    "jars":        ("jars", (0, 115, 393, 800)),
    "newjar":      ("newjar", (0, 50, 393, 770)),
    "jarpage":     ("jar", (0, 60, 393, 770)),
    "burp":        ("settings", (0, 535, 393, 770)),
    "taste":       ("jar", (0, 105, 393, 255)),
    "recipes":     ("recipe", (0, 110, 393, 770)),
    "bakes":       ("bakes", (0, 110, 393, 525)),
    "insights":    ("insights", (0, 110, 393, 780)),
    "search":      ("search", (0, 110, 393, 400)),
    "together":    ("safety", (0, 50, 393, 470)),
    "webimport":   ("settings4", (0, 125, 393, 365)),
    "export":      ("settings4", (0, 375, 393, 765)),
    "ai":          ("settings5", (0, 285, 393, 670)),
    "people":      ("settings", (0, 165, 393, 520)),
    "lists":       ("lists", (0, 110, 393, 770)),
    # 7.0
    "live":        ("jars", (0, 205, 393, 328)),
    "serving":     ("serving", (0, 90, 393, 565)),
    "salt":        ("saltcalc", (0, 145, 393, 330)),
    "jarsafety":   ("jarsafety", (0, 380, 393, 530)),
    "safecheck":   ("safecheck", (0, 130, 393, 735)),
    "flip":        ("flip", (0, 150, 393, 515)),
    # 7.3
    "log":         ("logbar", (0, 620, 393, 790)),
    "friend":      ("friend", (0, 60, 393, 770)),
}


def shoot(udid, raw, names):
    os.makedirs(raw, exist_ok=True)
    for name in names or RAW:
        for look, tag in (("light", "day"), ("dark", "night")):
            subprocess.run(["xcrun", "simctl", "ui", udid, "appearance", look], check=True)
            subprocess.run(["xcrun", "simctl", "terminate", udid, BUNDLE], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            subprocess.run(["xcrun", "simctl", "launch", udid, BUNDLE, "-uiTesting", "-sample"] + RAW[name].split(), check=True, stdout=subprocess.DEVNULL)
            time.sleep(5)
            subprocess.run(["xcrun", "simctl", "io", udid, "screenshot", "--type=png", os.path.join(raw, f"{name}-{tag}.png")], check=True, stderr=subprocess.DEVNULL)
        print(name, flush=True)
    subprocess.run(["xcrun", "simctl", "terminate", udid, BUNDLE], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def cut(raw, names):
    os.makedirs(OUT, exist_ok=True)
    for name in names or CUTS:
        src, box = CUTS[name]
        for tag in ("day", "night"):
            image = Image.open(os.path.join(raw, f"{src}-{tag}.png")).convert("RGB")
            scale = image.width / 393                      # pixels a point (3 on an iPhone)
            if box:
                image = image.crop(tuple(round(scale * v) for v in box))
            image = image.resize((round(image.width * PPP / scale), round(image.height * PPP / scale)), Image.LANCZOS)
            path = os.path.join(OUT, f"guide-{name}-{tag}.jpg")
            image.save(path, quality=80, optimize=True, progressive=True)
            print(f"{os.path.basename(path)}  {image.width // PPP} x {image.height // PPP} points  {os.path.getsize(path) // 1024} KB")


if __name__ == "__main__":
    if len(sys.argv) >= 4 and sys.argv[1] == "shoot":
        shoot(sys.argv[2], sys.argv[3], sys.argv[4:])
    elif len(sys.argv) >= 3 and sys.argv[1] == "cut":
        cut(sys.argv[2], sys.argv[3:])
    else:
        print(__doc__)
