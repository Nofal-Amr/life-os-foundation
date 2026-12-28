#!/usr/bin/env python3
"""Uses the real APK on a running emulator, the way a person would:

    python3 tool/phone_check.py life-os-app.apk pictures/

Opens it with sample data, adds things by typing, lets a reminder ring with the
app closed, then restarts the phone and checks that the reminders are still set.
Needs adb and Pillow. Sends nothing anywhere: sample data stays on the emulator.
"""

import base64
import io
import pathlib
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

from PIL import Image

APP = "app.lifeos.next"
apk, folder = sys.argv[1], pathlib.Path(sys.argv[2])
folder.mkdir(parents=True, exist_ok=True)


def adb(*args, check=True, timeout=120):
    run = subprocess.run(["adb", *args], capture_output=True, timeout=timeout)
    if check and run.returncode:
        raise RuntimeError(f"adb {' '.join(args)}: {run.stderr.decode()}{run.stdout.decode()}")
    return run.stdout


def shell(command, check=True):
    return adb("shell", command, check=check).decode(errors="replace")


def booted():
    adb("wait-for-device", timeout=300)
    until("the phone to start", lambda: shell("getprop sys.boot_completed", check=False).strip() == "1", 300)
    until("the home screen", lambda: "Success" in shell("cmd package list packages android && echo Success", check=False), 60)
    shell("input keyevent 82", check=False)


def until(what, test, seconds=40):
    end = time.time() + seconds
    while time.time() < end:
        found = test()
        if found:
            return found
        time.sleep(1)
    raise RuntimeError(f"Waited {seconds} s for {what}")


def nodes():
    shell("uiautomator dump /sdcard/ui.xml", check=False)
    raw = adb("exec-out", "cat", "/sdcard/ui.xml", check=False)
    try:
        return list(ET.fromstring(raw).iter("node"))
    except ET.ParseError:
        return []


def spot(words):
    """The middle of the smallest thing on the screen that says `words`."""
    found = []
    for node in nodes():
        said = node.get("content-desc", "") + "\n" + node.get("text", "")
        if words in said:
            a, b, c, d = map(int, re.findall(r"-?\d+", node.get("bounds")))
            found.append(((c - a) * (d - b), (a + c) // 2, (b + d) // 2))
    return min(found)[1:] if found else None


def see(words, seconds=40):
    return until(f"“{words}” on the screen", lambda: spot(words), seconds)


def tap(words, hold=False):
    x, y = see(words)
    shell(f"input swipe {x} {y} {x} {y} 900" if hold else f"input tap {x} {y}")
    time.sleep(1.5)


def picture(name):
    image = Image.open(io.BytesIO(adb("exec-out", "screencap", "-p"))).convert("RGB")
    image.thumbnail((400, 900))
    image.save(folder / f"{name}.jpg", quality=70)
    print(f"  picture: {name}")


def alarms():
    """How many alarms Android holds for the app."""
    held = shell("dumpsys alarm")
    return len(re.findall(r"^\s*(?:RTC_WAKEUP|RTC|ELAPSED_WAKEUP) #\d+: Alarm\{.*" + re.escape(APP), held, re.M))


def notified(words):
    return words in shell("dumpsys notification --noredact")


def start():
    shell(f"am start -W -n {APP}/.MainActivity")


def main():
    booted()
    print("Installing")
    adb("install", "-r", apk, timeout=300)
    adb("logcat", "-c")
    start()

    see("Try it first", 90)
    picture("1-sign-in")
    tap("Try it first")
    see("Today's plan" if spot("Today's plan") else "Today")
    time.sleep(2)
    picture("2-today")

    print("Adding by typing")
    tap("Add by speaking", hold=True)
    see("on your mind")
    shell("input text 'dentist%stomorrow%s7pm,%s120%slunch'")
    see("Add 2")
    picture("3-adding")
    tap("Add 2")
    tap("Tasks")
    see("dentist")
    picture("4-tasks")
    tap("Calendar")
    picture("5-calendar")

    print("Letting a reminder ring with the app closed")
    tap("More")
    tap("Settings")
    see("Test a reminder")
    if spot("Reminders are blocked"):
        x, y = spot("Allow")
        shell(f"input tap {x} {y}")
        time.sleep(3)
        if spot("send you notifications"):
            shell("uiautomator dump /sdcard/ui.xml", check=False)
            tap("Allow")
        until("permission to notify", lambda: not spot("Reminders are blocked"))
    picture("6-settings")
    tap("Test a reminder")
    shell("input keyevent HOME")
    until("the reminder to ring", lambda: notified("Reminders work"), 40)
    shell("cmd statusbar expand-notifications")
    time.sleep(2)
    picture("7-reminder")
    shell("cmd statusbar collapse")
    before = until("alarms to be set", alarms)
    print(f"  {before} alarms set")

    print("Restarting the phone")
    adb("reboot")
    time.sleep(10)
    booted()
    after = until("the alarms to come back", alarms, 90)
    print(f"  {after} alarms after the restart")
    if after < before * 0.9:
        raise RuntimeError(f"{before - after} alarms were lost in the restart")
    start()
    see("Tasks", 60)
    tap("Tasks")
    see("dentist")
    print("  what was added is still there")


def trouble():
    log = adb("logcat", "-d", check=False).decode(errors="replace").splitlines()
    return [l for l in log if "FATAL EXCEPTION" in l or " E flutter" in l or (APP in l and " E AndroidRuntime" in l)]


failed = None
try:
    main()
    print("All of it worked")
except Exception as error:  # noqa: BLE001: the pictures below say where it stopped
    failed = error
    print(f"FAILED: {error}")
    try:
        picture("9-where-it-stopped")
        print("On the screen:", [n.get("content-desc") or n.get("text") for n in nodes() if n.get("content-desc") or n.get("text")])
        print("\n".join(adb("logcat", "-d", "-t", "300", "*:W", check=False).decode(errors="replace").splitlines()[-120:]))
    except Exception as error2:  # noqa: BLE001
        print(f"No picture: {error2}")

problems = trouble()
if problems:
    print("Errors in the log:", *problems[:40], sep="\n")

# The pictures are in the log too, for anyone who can read the log but not download files.
print("::group::Pictures")
for file in sorted(folder.glob("*.jpg")):
    print(f"@@{file.stem} {base64.b64encode(file.read_bytes()).decode()}")
print("::endgroup::")
sys.exit(1 if failed or problems else 0)
