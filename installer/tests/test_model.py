# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte

import unittest

import yaml
from klevix_installer.autoinstall import kernel_arg, parse
from klevix_installer.model import (
    Account,
    ConfigError,
    InstallConfig,
    Network,
    StaticAddress,
    suggest_hostname,
    validate_account,
    validate_network,
)

MINIMAL = """
version: 1
disk:
  device: largest
  encryption:
    passphrase: correct horse battery
account:
  username: luciano
  password: secret123
"""


class AccountTests(unittest.TestCase):
    def test_hostname_suggestion(self):
        name = suggest_hostname()
        self.assertRegex(name, r"^klevix-[a-z0-9]{6}$")

    def test_rejects_bad_user_names(self):
        for bad in ("Luciano", "1abc", "root", "a b", ""):
            with self.assertRaises(ConfigError, msg=bad):
                validate_account(Account(username=bad, password="secret123"))

    def test_rejects_short_password_and_bad_hostname(self):
        with self.assertRaises(ConfigError):
            validate_account(Account(username="ok", password="123"))
        with self.assertRaises(ConfigError):
            validate_account(Account(username="ok", password="secret123", hostname="-bad"))


class NetworkTests(unittest.TestCase):
    def static(self, **kw):
        values = {
            "interface": "enp1s0",
            "address": "192.168.1.50/24",
            "gateway": "192.168.1.1",
            "dns": ["1.1.1.1"],
        }
        values.update(kw)
        return Network(mode="static", static=StaticAddress(**values))

    def test_valid_static(self):
        validate_network(self.static())

    def test_static_needs_a_prefix(self):
        with self.assertRaisesRegex(ConfigError, "prefix"):
            validate_network(self.static(address="192.168.1.50"))

    def test_gateway_in_the_network(self):
        with self.assertRaisesRegex(ConfigError, "same network"):
            validate_network(self.static(gateway="10.0.0.1"))

    def test_network_broadcast_and_gateway_are_refused(self):
        with self.assertRaisesRegex(ConfigError, "network address"):
            validate_network(self.static(address="216.144.243.56/29", gateway="216.144.243.57"))
        with self.assertRaisesRegex(ConfigError, "broadcast"):
            validate_network(self.static(address="216.144.243.63/29", gateway="216.144.243.57"))
        with self.assertRaisesRegex(ConfigError, "same as the gateway"):
            validate_network(self.static(address="216.144.243.57/29", gateway="216.144.243.57"))
        validate_network(self.static(address="216.144.243.59/29", gateway="216.144.243.57"))

    def test_messages_name_the_field(self):
        with self.assertRaisesRegex(ConfigError, "^User name: "):
            validate_account(Account(username="", password="secret123"))

    def test_bad_dns(self):
        with self.assertRaises(ConfigError):
            validate_network(self.static(dns=["dns.example"]))


class AutoinstallTests(unittest.TestCase):
    def test_minimal_file_uses_klevix_defaults(self):
        cfg, interactive = parse(MINIMAL, "test")
        self.assertFalse(interactive)
        self.assertEqual((cfg.keyboard.layout, cfg.keyboard.variant), ("us", "intl"))
        self.assertTrue(cfg.disk.encryption.enabled)
        self.assertEqual(cfg.network.mode, "dhcp")
        self.assertEqual(cfg.finish, "reboot")
        self.assertRegex(cfg.account.hostname, r"^klevix-")

    def test_unattended_file_is_validated(self):
        data = yaml.safe_load(MINIMAL)
        data["disk"]["encryption"]["passphrase"] = "short"
        with self.assertRaisesRegex(ConfigError, "Passphrase"):
            parse(yaml.safe_dump(data), "test")

    def test_interactive_file_may_be_incomplete(self):
        cfg, interactive = parse("version: 1\ninteractive: true\nlocale: nl_NL.UTF-8\n", "test")
        self.assertTrue(interactive)
        self.assertEqual(cfg.locale, "nl_NL.UTF-8")

    def test_unknown_keys_and_versions_are_errors(self):
        with self.assertRaisesRegex(ConfigError, "unknown keys: partitions"):
            parse("version: 1\npartitions: []\n", "test")
        with self.assertRaisesRegex(ConfigError, "version"):
            parse("version: 2\n", "test")
        with self.assertRaisesRegex(ConfigError, "YAML"):
            parse("version: [1\n", "test")

    def test_nvidia_accepts_booleans(self):
        data = yaml.safe_load(MINIMAL)
        data["options"] = {"nvidia": False, "browser": "brave"}
        cfg, _ = parse(yaml.safe_dump(data), "test")
        self.assertEqual(cfg.options.nvidia, "no")
        self.assertEqual(cfg.options.browser, "brave")

    def test_redacted_hides_secrets(self):
        cfg, _ = parse(MINIMAL, "test")
        text = str(cfg.redacted())
        self.assertNotIn("secret123", text)
        self.assertNotIn("correct horse", text)

    def test_kernel_arg(self):
        cmdline = "boot=live quiet klevix.autoinstall=https://example.com/a.yaml klevix.installer"
        self.assertEqual(kernel_arg(cmdline, "klevix.autoinstall"), "https://example.com/a.yaml")
        self.assertIsNone(kernel_arg(cmdline, "klevix.other"))


class ConfigTests(unittest.TestCase):
    def test_beta_strategies_are_refused(self):
        cfg, _ = parse(MINIMAL, "test")
        cfg.disk.strategy = "dual-boot"
        with self.assertRaisesRegex(ConfigError, "beta"):
            cfg.validate()

    def test_defaults(self):
        cfg = InstallConfig()
        self.assertEqual(cfg.locale, "en_US.UTF-8")
        self.assertEqual(cfg.options.browser, "firefox")


class CatalogTests(unittest.TestCase):
    def test_timezones_include_aliases(self):
        import tempfile
        from pathlib import Path

        from klevix_installer.catalog import timezones

        with tempfile.TemporaryDirectory() as tmp:
            for name in (
                "Europe/Brussels",
                "Europe/Amsterdam",
                "America/Argentina/Cordoba",
                "posix/Europe/Paris",
            ):
                path = Path(tmp, name)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(b"TZif")
            zones = timezones(Path(tmp))
        self.assertIn("Europe/Amsterdam", zones)
        self.assertIn("America/Argentina/Cordoba", zones)
        self.assertNotIn("posix/Europe/Paris", zones)
        self.assertIn("Etc/UTC", zones)


if __name__ == "__main__":
    unittest.main()
