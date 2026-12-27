# Changelog

## 1.0.0 - 2026-12-27

First release.

- Finds x64 updates for Windows 11, Windows 10 and Windows Server in the Microsoft Update Catalog
- Downloads from Microsoft's CDN and checks every file against the hashes in the catalog
- Saves each cumulative update with all of its checkpoint updates and a JSON file that describes the set
- Checks a saved cumulative update and returns only the file to pass to DISM
- Keeps an update folder current and removes superseded updates
