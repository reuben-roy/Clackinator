"""Run from the repository root on a logged-in Mac. No production bundle IDs or listeners."""
from contextlib import contextmanager
from pathlib import Path
import os
import plistlib
import shutil
import subprocess
import tempfile
import time
import uuid


def build(root, identifiers, identity):
    binary = root / "Probe"
    subprocess.run([
        "xcrun", "swiftc", "-parse-as-library", "Core/App/ClackinatorLifecycle.swift",
        "Core/Models/AppChannel.swift", "Core/Support/KeyboardPermissionManager.swift",
        "Tests/InstanceProbe.swift", "-o", binary,
    ], check=True)
    paths = []
    for index, identifier in enumerate(identifiers):
        app = root / f"Probe{index}.app"
        path = app / "Contents/MacOS/Probe"
        path.parent.mkdir(parents=True)
        shutil.copy(binary, path)
        (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
            "CFBundleExecutable": "Probe", "CFBundlePackageType": "APPL",
            "CFBundleIdentifier": identifier, "CFBundleName": "Probe",
            "CFBundleVersion": "1", "LSUIElement": True,
        }))
        sandbox = ["--entitlements", "Config/ClackinatorAppStore.entitlements"] if index else []
        subprocess.run(["codesign", "--force", "--sign", identity, *sandbox, app], check=True)
        paths.append(path)
    return paths


@contextmanager
def launch(root, paths, identifiers, channels, flags):
    children, logs = [], []
    try:
        for channel in channels:
            log = root / uuid.uuid4().hex
            with log.open("wb") as output:
                child = subprocess.Popen([paths[channel], *identifiers, *flags], stdout=output)
            children.append(child)
            logs.append(log)
        yield children, lambda: [log.read_text().splitlines() for log in logs]
    finally:
        for child in children:
            if child.poll() is None:
                child.terminate()
        for child in children:
            try:
                child.wait(timeout=2)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait()


def wait_until(predicate):
    deadline = time.monotonic() + 7
    while not predicate():
        if time.monotonic() >= deadline:
            raise RuntimeError("Launch probe timed out")
        time.sleep(0.05)


def verify(root):
    stem = "com.clackinator.qa" + uuid.uuid4().hex
    identifiers = [stem + ".direct", stem + ".store"]
    identity = os.getenv("CLACK_PROBE_IDENTITY", "-")
    signed = identity != "-"
    paths = build(root, identifiers, identity)
    flags = [] if signed else ["--exercise-election"]
    for channel in [0, 1]:
        for args in ([["--verify"]] if signed else [[], ["--verify"], ["--local-preview", "--verify"]]):
            result = subprocess.run([paths[channel], *identifiers, *args], check=True,
                                    stdout=subprocess.PIPE, timeout=5)
            assert not result.stdout, "Verification launched a menu"
        with launch(root, paths, identifiers, [channel], ["--local-preview"]) as (_, reports):
            wait_until(lambda: "primary" in reports()[0] and "icon" in reports()[0])
            assert "signed" not in reports()[0], "Preview enabled login registration"
    for channels in [[0], [1], [0, 0], [1, 1], [0, 1], [1, 0], [0, 1, 0, 1, 0, 1]]:
        with launch(root, paths, identifiers, channels, flags) as (children, reports):
            def ready():
                events = sum(reports(), [])
                return ("primary" in events and "icon" in events
                        and (len(channels) == 1 or "reopen" in events)
                        and sum(child.poll() is None for child in children) == 1)
            wait_until(ready)
            events = sum(reports(), [])
            assert events.count("primary") == events.count("icon") == 1, reports()
            assert events.count("signed") == int(signed), reports()
            assert all(child.poll() in (None, 0) for child in children), reports()
            print(channels, reports(), flush=True)
    with launch(root, paths, identifiers, [0], flags) as (old, first):
        wait_until(lambda: "primary" in first()[0])
        with launch(root, paths, identifiers, [1], flags) as (_, second):
            time.sleep(0.25)
            old[0].terminate()
            old[0].wait(timeout=2)
            wait_until(lambda: "primary" in second()[0] and "icon" in second()[0])
            print("Replacement took over after previous process exited", flush=True)


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Enable Python assertions for this test")
    with tempfile.TemporaryDirectory(dir="/private/tmp") as directory:
        verify(Path(directory))
