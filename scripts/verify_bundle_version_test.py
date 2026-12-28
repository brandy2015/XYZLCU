#!/usr/bin/env python3
"""Read-only checks for stable and candidate bundle version metadata."""
import plistlib
import unittest

from verify_release_archive import checked_bundle_info, requires_app_helper
from test_unified_app import checked_local_bundle_info


class BundleVersionTests(unittest.TestCase):
    def test_unified_app_release_boundary(self):
        for version in ("1.1.7", "2.0.0-rc.1"):
            self.assertFalse(requires_app_helper(version))
        for version in ("2.0.0-rc.2", "2.0.0-rc.10", "2.0.0", "2.0.1-rc.1", "3.0.0"):
            self.assertTrue(requires_app_helper(version))
        with self.assertRaises(ValueError):
            requires_app_helper("2.0.0-dev.3")

    @staticmethod
    def sample(short="2.0.0", marker="2.0.0-rc.1"):
        fields = {"CFBundleShortVersionString": short}
        if marker is not None:
            fields["XYZLCUDevelopmentVersion"] = marker
        return plistlib.dumps(fields)

    def test_stable_without_marker(self):
        info = checked_bundle_info(self.sample("1.1.7", None), "1.1.7")
        self.assertEqual(info["CFBundleShortVersionString"], "1.1.7")

    def test_exact_candidate(self):
        info = checked_bundle_info(self.sample(), "2.0.0-rc.1")
        self.assertEqual(info["XYZLCUDevelopmentVersion"], "2.0.0-rc.1")

    def test_wrong_short_version(self):
        for short in ["1.2.0", "2.0.0-rc.1", "2.0", 2]:
            with self.subTest(short=short), self.assertRaisesRegex(ValueError, "CFBundleShortVersionString"):
                checked_bundle_info(self.sample(short), "2.0.0-rc.1")

    def test_wrong_or_absent_marker(self):
        for marker in [None, "2.0.0", "2.0.0-rc.2", "2.0.0-dev.1", 1]:
            with self.subTest(marker=marker), self.assertRaisesRegex(ValueError, "XYZLCUDevelopmentVersion"):
                checked_bundle_info(self.sample(marker=marker), "2.0.0-rc.1")

    def test_rc_is_not_stable(self):
        with self.assertRaisesRegex(ValueError, "XYZLCUDevelopmentVersion"):
            checked_bundle_info(self.sample(), "2.0.0")

    def test_reject_invalid_release_version(self):
        with self.assertRaisesRegex(ValueError, "Invalid release"):
            checked_bundle_info(self.sample(), "2.0.0-dev.1")

    def test_local_development_marker_never_relaxes_the_release_gate(self):
        version = "2.0.0-dev.20261229"
        metadata = {"CFBundleShortVersionString": "2.0.0", "XYZLCUDevelopmentVersion": version, "CFBundleVersion": "48"}
        raw = plistlib.dumps(metadata)
        self.assertEqual(checked_local_bundle_info(raw, version), metadata)
        with self.assertRaises(ValueError):
            checked_bundle_info(raw, version)
        with self.assertRaises(ValueError):
            requires_app_helper(version)
        for candidate in ["2.0.0", "2.0.0-rc.3", "2.0.0-dev.0", "2.0.0-dev.01", "2.0.0-dev.2"]:
            with self.subTest(candidate=candidate), self.assertRaises(ValueError):
                checked_local_bundle_info(raw, candidate)
        for field in metadata:
            for wrong in [None, "invalid", 48]:
                broken = dict(metadata)
                if wrong is None:
                    del broken[field]
                else:
                    broken[field] = wrong
                with self.subTest(field=field, wrong=wrong), self.assertRaises(ValueError):
                    checked_local_bundle_info(plistlib.dumps(broken), version)
        duplicate = raw.replace(b"<dict>", b"<dict><key>CFBundleVersion</key><string>48</string>")
        with self.assertRaisesRegex(ValueError, "Duplicate Info.plist key"):
            checked_local_bundle_info(duplicate, version)

    def test_duplicate_field(self):
        duplicate = self.sample().replace(b"<dict>", b"<dict><key>XYZLCUDevelopmentVersion</key><string>2.0.0-rc.2</string>")
        with self.assertRaisesRegex(ValueError, "Duplicate Info.plist key"):
            checked_bundle_info(duplicate, "2.0.0-rc.1")


if __name__ == "__main__":
    unittest.main()
