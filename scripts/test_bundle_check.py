# Tests for bundle-check: python3 -I scripts/test_bundle_check.py -v
#
# Each test builds a throwaway package in a temp folder (an Info.plist and one small binary stamped as the test
# says, and with sparkle=True a signed stand-in for Sparkle.framework) and runs the script on it. What is protected
# is the refusal: a package whose binaries say the wrong thing about the system or the SDK they were built for, that
# points into the build machine, that is signed in a way its kind of package may not be, or that keeps Sparkle's
# sandbox services, does not pass.
import os
import plistlib
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "bundle-check")

# The seven keys of App/cozydev.entitlements, which the app is signed with and which a helper never carries.
SEVEN = [
    "com.apple.security.personal-information.location",
    "com.apple.security.automation.apple-events",
    "com.apple.security.device.audio-input",
    "com.apple.security.device.camera",
    "com.apple.security.personal-information.addressbook",
    "com.apple.security.personal-information.calendars",
    "com.apple.security.personal-information.photos-library",
]
# A whole set of the Sparkle keys a package that follows a feed carries.
FEED = {"SUFeedURL": "https://updates.cozydev.io/appcast.xml", "SUPublicEDKey": "a-key",
        "SUVerifyUpdateBeforeExtraction": True, "SURequireSignedFeed": True, "SUEnableAutomaticChecks": True,
        "SUAllowsAutomaticUpdates": False}
# The one runtime exception of App/cozydev-dev.entitlements, which only an ad hoc package may carry.
LIBVAL = "com.apple.security.cs.disable-library-validation"
# The five folder usage descriptions of App/Info.plist: what a program in a tab says when it reaches a protected
# folder.
FOLDERS = {
    "NSDownloadsFolderUsageDescription":
        "A program running within cozydev would like to access files in your Downloads folder.",
    "NSDesktopFolderUsageDescription":
        "A program running within cozydev would like to access files on your Desktop.",
    "NSDocumentsFolderUsageDescription":
        "A program running within cozydev would like to access files in your Documents folder.",
    "NSRemovableVolumesUsageDescription":
        "A program running within cozydev would like to access files on a removable volume.",
    "NSNetworkVolumesUsageDescription":
        "A program running within cozydev would like to access files on a network volume.",
}


def entitlements_file(directory, keys):
    path = os.path.join(directory, "entitlements.plist")
    with open(path, "wb") as fh:
        plistlib.dump({key: True for key in keys}, fh)
    return path


class BundleCheckTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.count = 0

    def compile(self, path, minos, sdk, extra=()):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        source = subprocess.run(
            ["clang", "-x", "c", "-", "-o", path, f"-Wl,-platform_version,macos,{minos},{sdk}", *extra],
            input="int main(void){return 0;}", text=True, capture_output=True)
        self.assertEqual(source.returncode, 0, source.stderr)

    def sign(self, path, runtime=True, entitlements=None, identifier=None):
        args = ["codesign", "-f", "-s", "-"]
        if runtime:
            args += ["-o", "runtime"]
        if entitlements is not None:
            args += ["--entitlements", entitlements_file(self.tmp, entitlements)]
        if identifier:
            args += ["-i", identifier]
        result = subprocess.run([*args, path], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def framework(self, app, minos, sdk, xpc):
        """A stand-in for Sparkle.framework laid out as Sparkle ships it (Versions/B, Current and the top-level links
        to it), with its library, Autoupdate and Updater.app, and with xpc an XPCServices folder holding one service;
        unsigned. Gives the paths to sign, inside out."""
        fw = os.path.join(app, "Contents", "Frameworks", "Sparkle.framework")
        b = os.path.join(fw, "Versions", "B")
        self.compile(os.path.join(b, "Sparkle"), minos, sdk, ["-dynamiclib", "-install_name",
                                                            "@rpath/Sparkle.framework/Versions/B/Sparkle"])
        self.compile(os.path.join(b, "Autoupdate"), minos, sdk)
        updater = os.path.join(b, "Updater.app")
        self.compile(os.path.join(updater, "Contents", "MacOS", "Updater"), minos, sdk)
        self.info(os.path.join(updater, "Contents", "Info.plist"), "Updater", "org.sparkle-project.Sparkle.Updater")
        self.info(os.path.join(b, "Resources", "Info.plist"), "Sparkle", "org.sparkle-project.Sparkle")
        os.symlink("B", os.path.join(fw, "Versions", "Current"))
        tops = ["Sparkle", "Autoupdate", "Updater.app", "Resources"]
        signed = [os.path.join(b, "Autoupdate"), updater]
        if xpc:
            service = os.path.join(b, "XPCServices", "Downloader.xpc")
            self.compile(os.path.join(service, "Contents", "MacOS", "Downloader"), minos, sdk)
            self.info(os.path.join(service, "Contents", "Info.plist"), "Downloader",
                      "org.sparkle-project.DownloaderService")
            tops.append("XPCServices")
            signed.insert(0, service)
        for top in tops:
            os.symlink(os.path.join("Versions", "Current", top), os.path.join(fw, top))
        return signed + [fw]

    def info(self, path, executable, identifier):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as fh:
            plistlib.dump({"CFBundleExecutable": executable, "CFBundleIdentifier": identifier,
                           "CFBundlePackageType": "APPL" if executable != "Sparkle" else "FMWK"}, fh)

    def package(self, minos="15.0", sdk="27.2", extra=(), plist_minimum="15.0", binary="Contents/MacOS/x",
                sign=True, runtime=True, app_entitlements=None, helper_entitlements=None, sparkle=False, xpc=False,
                icon=True, notices=True, folders=FOLDERS, plist=None, **keys):
        """A package with a plist and one compiled binary (none when binary is None); a keyword to extend with is
        added to the plist. Signed as it should be (ad hoc, hardened runtime, the seven on the app and with Sparkle
        the one exception too, nothing on a helper or in Sparkle) unless a test says otherwise. Unless icon=False it carries
        its icon: an empty Assets.car, an AppIcon.icns and the two plist keys. Unless a test gives its own
        folders, it carries the five folder usage descriptions. A helper_entitlements, a list, adds a tool at
        Contents/Helpers/h; sparkle adds the stand-in framework, with its XPC services when xpc."""
        if app_entitlements is None:
            app_entitlements = SEVEN + [LIBVAL] if sparkle else SEVEN
        self.count += 1
        app = os.path.join(self.tmp, f"app{self.count}", "t.app")
        os.makedirs(os.path.join(app, "Contents"))
        info = {"LSMinimumSystemVersion": plist_minimum, "CFBundleExecutable": "x",
                "CFBundleIdentifier": "io.cozydev.test", **folders, **keys, **(plist or {})}
        if icon:
            info = {"CFBundleIconFile": "AppIcon", "CFBundleIconName": "AppIcon", **info}
            os.makedirs(os.path.join(app, "Contents", "Resources"))
            for name in ("Assets.car", "AppIcon.icns"):
                open(os.path.join(app, "Contents", "Resources", name), "wb").close()
        if notices:
            os.makedirs(os.path.join(app, "Contents", "Resources"), exist_ok=True)
            for name in ("LICENSE", "THIRD_PARTY_NOTICES.md"):
                with open(os.path.join(app, "Contents", "Resources", name), "w") as fh:
                    fh.write("text\n")
        with open(os.path.join(app, "Contents", "Info.plist"), "wb") as fh:
            plistlib.dump(info, fh)
        built = []
        if binary is not None:
            built.append(binary)
        if helper_entitlements is not None:
            built.append("Contents/Helpers/h")
        for rel in built:
            self.compile(os.path.join(app, rel), minos, sdk, extra)
        sparkle_parts = self.framework(app, minos, sdk, xpc) if sparkle else []
        if sign:
            for part in sparkle_parts:
                self.sign(part, runtime)
            for rel in built:
                keys = helper_entitlements if rel == "Contents/Helpers/h" else None
                self.sign(os.path.join(app, rel), runtime, keys)
            self.sign(app, runtime, app_entitlements)
        return app

    def check(self, app, *args, env=None):
        result = subprocess.run(["python3", "-I", SCRIPT, app, *args], capture_output=True, text=True, env=env)
        return result.returncode, result.stderr

    def test_a_package_that_cannot_say_why_a_program_in_a_tab_reaches_a_protected_folder_is_refused(self):
        # A program in a tab that reads Downloads must say why, or macOS shows a prompt with no reason in it.
        key = "NSDownloadsFolderUsageDescription"
        missing = {k: v for k, v in FOLDERS.items() if k != key}
        code, err = self.check(self.package(folders=missing), "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn(key, err)
        code, err = self.check(self.package(folders=dict(FOLDERS, **{key: ""})), "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn(key, err)

    def test_a_package_without_its_licence_and_notices_is_refused(self):
        app = self.package(sign=True, notices=False)
        code, err = self.check(app)
        self.assertEqual(code, 1)
        self.assertIn("THIRD_PARTY_NOTICES.md", err)
        self.assertIn("LICENSE", err)

    def test_a_binary_stamped_with_the_targets_version_as_its_sdk_is_refused(self):
        app = self.package(minos="15.0", sdk="15.0")
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("Contents/MacOS/x", err)
        self.assertIn("sdk 15.0", err)

    def test_a_binary_built_for_an_older_system_than_the_package_says_is_refused(self):
        app = self.package(minos="14.0", sdk="27.2")
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("minos 14.0", err)

    def test_a_search_path_into_the_build_machines_toolchain_is_refused(self):
        app = self.package(minos="15.0", sdk="27.2", extra=["-Wl,-rpath,/Applications/Xcode.app/Contents/Developer/x"])
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("/Applications/Xcode.app", err)

    def test_a_package_stamped_as_it_should_be_passes(self):
        app = self.package(minos="15.0", sdk="27.2", extra=["-Wl,-rpath,@executable_path/../Frameworks"])
        self.assertEqual(self.check(app, "--sdk", "27.2")[0], 0)

    def test_a_file_is_a_binary_by_its_magic_number_not_its_name(self):
        app = self.package()
        tool = os.path.join(app, "Contents", "Helpers", "tool.txt")
        self.compile(tool, "14.0", "27.2")
        self.sign(tool)
        self.sign(app, entitlements=SEVEN)
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        for line in err.splitlines():
            self.assertIn("Contents/Helpers/tool.txt", line)

    def test_a_helper_that_carries_an_entitlement_is_refused(self):
        app = self.package(sign=True, helper_entitlements=["com.apple.security.device.camera"])
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("Contents/Helpers/h", err)

    def test_a_helper_whose_entitlements_cannot_be_read_is_refused(self):
        app = self.package(sign=True, helper_entitlements=[])
        # A codesign that reads every signature but fails to give the entitlements of Contents/Helpers/h.
        stub = os.path.join(self.tmp, "stub")
        os.makedirs(stub)
        with open(os.path.join(stub, "codesign"), "w") as fh:
            fh.write('#!/bin/sh\n'
                     'case "$*" in *--entitlements*Helpers/h) echo "codesign: cannot read" >&2; exit 1 ;; esac\n'
                     'exec /usr/bin/codesign "$@"\n')
        os.chmod(os.path.join(stub, "codesign"), 0o755)
        env = dict(os.environ, PATH=stub + os.pathsep + os.environ.get("PATH", ""))
        code, err = self.check(app, "--sdk", "27.2", env=env)
        self.assertEqual(code, 1)
        self.assertIn("Contents/Helpers/h", err)

    def test_an_app_whose_entitlements_are_not_the_files_is_refused(self):
        app = self.package(sign=True, app_entitlements=SEVEN + ["com.apple.security.device.bluetooth"])
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("com.apple.security.device.bluetooth", err)

    def test_a_binary_signed_without_the_hardened_runtime_is_refused(self):
        app = self.package(sign=True, runtime=False)
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("hardened runtime", err)

    def test_a_package_that_is_not_signed_at_all_is_refused(self):
        app = self.package(sign=False)
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("not signed", err)

    def test_a_package_with_no_binary_at_all_is_refused(self):
        app = self.package(binary=None, sign=False)
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("no binary", err)

    def test_sparkles_services_for_a_sandbox_left_in_the_package_are_refused(self):
        app = self.package(sign=True, sparkle=True, xpc=True)
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("XPCServices", err)

    def test_a_package_to_be_given_out_with_a_runtime_exception_is_refused(self):
        app = self.package(sign=True, sparkle=True, app_entitlements=SEVEN + [LIBVAL])
        code, err = self.check(app, "--sdk", "27.2", "--team", "ABCDE12345")
        self.assertEqual(code, 1)
        self.assertIn("com.apple.security.cs.disable-library-validation", err)

    def test_a_package_to_be_given_out_that_the_team_did_not_sign_is_refused(self):
        app = self.package(sign=True, sparkle=True, app_entitlements=SEVEN)
        code, err = self.check(app, "--sdk", "27.2", "--team", "ABCDE12345")
        self.assertEqual(code, 1)
        self.assertIn("ABCDE12345", err)

    def test_an_ad_hoc_package_with_sparkle_but_without_the_exception_is_refused(self):
        app = self.package(sign=True, sparkle=True, app_entitlements=SEVEN)
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn(LIBVAL, err)

    def test_sparkle_whose_current_version_is_a_copy_not_a_link_is_refused(self):
        app = self.package(sign=True, sparkle=True)
        versions = os.path.join(app, "Contents", "Frameworks", "Sparkle.framework", "Versions")
        os.remove(os.path.join(versions, "Current"))
        shutil.copytree(os.path.join(versions, "B"), os.path.join(versions, "Current"), symlinks=True)
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("Versions/Current", err)

    def test_an_ad_hoc_package_with_the_one_exception_passes(self):
        app = self.package(sign=True, sparkle=True, app_entitlements=SEVEN + [LIBVAL])
        self.assertEqual(self.check(app, "--sdk", "27.2")[0], 0)

    def test_a_package_without_its_icon_is_refused(self):
        app = self.package(minos="15.0", sdk="27.2", icon=False)
        code, err = self.check(app, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("Assets.car", err)
        self.assertIn("AppIcon.icns", err)
        self.assertIn("CFBundleIconName", err)

    def test_a_document_type_whose_files_would_show_a_blank_page_is_refused(self):
        # A bug that happened: the theme type drew its badge, yet a .cozytheme file in Finder was a blank page, because
        # a file's icon comes from the document type that opens it, which only draws the badge when asked to.
        theme_type = {"UTTypeIdentifier": "io.cozydev.theme", "UTTypeConformsTo": ["public.data", "public.content"],
                      "UTTypeIcons": {"UTTypeIconBadgeName": "ThemeBadge", "UTTypeIconText": "cozytheme"}}
        document = {"CFBundleTypeName": "cozydev Theme", "LSItemContentTypes": ["io.cozydev.theme"]}
        blank = self.package(plist={"UTExportedTypeDeclarations": [theme_type], "CFBundleDocumentTypes": [document]})
        code, err = self.check(blank, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("CFBundleTypeIconSystemGenerated", err)
        self.assertIn("io.cozydev.theme", err)
        badged = self.package(plist={"UTExportedTypeDeclarations": [theme_type],
                                     "CFBundleDocumentTypes": [dict(document, CFBundleTypeIconSystemGenerated=True)]})
        self.assertEqual(self.check(badged, "--sdk", "27.2")[0], 0)

    def test_a_badged_type_that_is_text_is_refused_since_finder_draws_its_text(self):
        # A bug that happened: in a clean guest a downloaded .cozytheme showed grey lines of its own JSON in Finder in
        # place of the badge, because a type conforming to public.json is text, and Finder draws a text file's contents.
        document = {"CFBundleTypeName": "cozydev Theme", "LSItemContentTypes": ["io.cozydev.theme"],
                    "CFBundleTypeIconSystemGenerated": True}
        def theme_type(conforms):
            return {"UTTypeIdentifier": "io.cozydev.theme", "UTTypeConformsTo": conforms,
                    "UTTypeIcons": {"UTTypeIconBadgeName": "ThemeBadge", "UTTypeIconText": "cozytheme"}}
        text = self.package(plist={"UTExportedTypeDeclarations": [theme_type(["public.json"])],
                                   "CFBundleDocumentTypes": [document]})
        code, err = self.check(text, "--sdk", "27.2")
        self.assertEqual(code, 1)
        self.assertIn("public.json", err)
        data = self.package(plist={"UTExportedTypeDeclarations": [theme_type(["public.data", "public.content"])],
                                   "CFBundleDocumentTypes": [document]})
        self.assertEqual(self.check(data, "--sdk", "27.2")[0], 0)

    def test_a_package_for_everyone_that_may_fetch_without_https_is_refused(self):
        app = self.package(sign=True, sparkle=True, plist=dict(FEED, NSAppTransportSecurity={"NSAllowsLocalNetworking": True}))
        code, err = self.check(app, "--channel", "release")
        self.assertEqual(code, 1); self.assertIn("NSAllowsLocalNetworking", err)

    def test_a_package_for_everyone_that_follows_a_feed_over_plain_http_is_refused(self):
        app = self.package(sign=True, sparkle=True, plist=dict(FEED, SUFeedURL="http://updates.cozydev.io/appcast.xml"))
        code, err = self.check(app, "--channel", "release")
        self.assertEqual(code, 1); self.assertIn("is not https", err)

    def test_a_package_for_everyone_that_follows_no_feed_is_refused(self):
        code, err = self.check(self.package(sign=True, sparkle=True), "--channel", "release")
        self.assertEqual(code, 1); self.assertIn("SUFeedURL", err)

    def test_a_package_with_a_feed_but_no_key_or_no_demand_for_a_signature_is_refused(self):
        app = self.package(sign=True, sparkle=True, plist={"SUFeedURL": "https://updates.cozydev.io/appcast.xml"})
        code, err = self.check(app)
        self.assertEqual(code, 1); self.assertIn("SUPublicEDKey", err)

    def test_a_package_whose_updater_offers_to_install_without_asking_is_refused(self):
        # Seen in guest 15: Sparkle's window offered "Automatically download and install updates in the future", and
        # the notes promise that cozydev never installs a version without asking.
        offering = {k: v for k, v in FEED.items() if k != "SUAllowsAutomaticUpdates"}
        code, err = self.check(self.package(sign=True, sparkle=True, plist=offering))
        self.assertEqual(code, 1); self.assertIn("SUAllowsAutomaticUpdates", err)

    def test_a_package_for_everyone_with_a_whole_feed_passes_and_a_development_package_needs_none(self):
        self.assertEqual(self.check(self.package(sign=True, sparkle=True, plist=FEED), "--channel", "release")[0], 0)
        self.assertEqual(self.check(self.package(sign=True, sparkle=True))[0], 0)


if __name__ == "__main__":
    unittest.main()
