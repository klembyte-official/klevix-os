# Apps

Own Qt 6 / QML + C++ apps, one directory each, each built as its own Debian package:

| App | Directory | Arrives |
| --- | --- | --- |
| Klevix Center (performance, store, updates, backup, migration) | `klevix-center/` | beta |
| Settings | `klevix-settings/` | v1 |
| File Explorer | `klevix-explorer/` | v1 |
| Welcome (first boot) | `klevix-welcome/` | v1 |

Apps call the `klevix` CLI (or its library) for system actions, so the CLI and
the GUI share one implementation.
