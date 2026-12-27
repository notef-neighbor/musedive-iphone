"""Validate the device payload before handing it to a signing tool."""
import plistlib
import sys
from pathlib import PurePosixPath
from zipfile import ZipFile

root = "Payload/AdvPilot.app/"
targets = {
    root + "PlugIns/MuseDiveBroadcast.appex/": "com.neighbor.musedive.broadcast",
    root: "com.neighbor.musedive",
    root + "PlugIns/AdvPilotWidgets.appex/": "com.neighbor.musedive.widgets",
    root + "PlugIns/AgentFlickKeyboard.appex/": "com.neighbor.musedive.keyboard",
}
with ZipFile(sys.argv[1]) as archive:
    names = archive.namelist()
    if len(names) != len(set(names)) or archive.testzip():
        sys.exit("Corrupt or duplicate ZIP entries")
    for name in names:
        path = PurePosixPath(name)
        if name != "Payload/" and not name.startswith(root):
            sys.exit("Unexpected payload root")
        if ".." in path.parts or "\\" in name or archive.getinfo(name).is_dir() is False and (
            name.lower().endswith((".mobileprovision", ".p12", ".p8", ".pem", ".xcconfig", ".env", "pairing.json"))
            or archive.getinfo(name).external_attr >> 28 == 10
        ):
            sys.exit("Unsafe or private payload entry")
    main = plistlib.loads(archive.read(root + "Info.plist"))
    for folder, identifier in targets.items():
        info = plistlib.loads(archive.read(folder + "Info.plist"))
        if info["CFBundleIdentifier"] != identifier or info["CFBundleSupportedPlatforms"] != ["iPhoneOS"]:
            sys.exit("Unexpected bundle or platform")
        if not archive.getinfo(folder + info["CFBundleExecutable"]).file_size:
            sys.exit("Empty executable")
        if info["MinimumOSVersion"] != "18.0" or any(
            info[key] != main[key] for key in ("CFBundleVersion", "CFBundleShortVersionString")
        ):
            sys.exit("Unexpected minimum OS or mismatched bundle versions")
        if folder.endswith("MuseDiveBroadcast.appex/"):
            if not main.get("ReplayGroup") or main["ReplayGroup"] != info.get("ReplayGroup"):
                sys.exit("Mismatched ReplayKit groups")
            if info["NSExtension"]["NSExtensionPointIdentifier"] != "com.apple.broadcast-services-upload":
                sys.exit("Missing ReplayKit upload extension")
        print(identifier, info["MinimumOSVersion"])
