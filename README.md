# Wallwidgy

A [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell) bar widget for browsing
wallpapers from [wallwidgy.app](https://wallwidgy.app) and applying them as your DMS wallpaper.

Modelled on the Wallhaven browser plugins for DMS: a bar pill opens a popout with a thumbnail
grid, click a wallpaper to download and apply it.

## Requirements

- DankMaterialShell >= 1.6.0
- `curl`, and the `dms` CLI on `PATH`
- Qt WebP image support (`qt6-imageformats`), because Wallwidgy serves `.webp` files

## Install

```bash
git clone https://github.com/randalthor17/wallwidgy-dms ~/.config/DankMaterialShell/plugins/wallwidgy
dms ipc call plugins reload wallwidgy
```

Enable it under Settings -> Plugins, then add it to DankBar.

## How it differs from the Wallhaven plugins

The Wallwidgy API returns a random sample (1 to 10 URLs per call) and has no search text, no
paging and no thumbnails. So:

- Filters are `category`, `color` and `type` (desktop or mobile), not free-text search.
- "Shuffle" fetches a new random batch. "More" appends another batch and skips duplicates.
- "Surprise me" fetches one random wallpaper with the current filters and applies it right away.
- Thumbnails are the full image, downscaled on decode.

## Settings

| Key | Default | Meaning |
| --- | --- | --- |
| `baseUrl` | `https://wallwidgy.app` | Wallwidgy deployment to query |
| `downloadDir` | DMS cycling folder, else current wallpaper's folder, else `~/Pictures` | Where applied wallpapers are saved |
| `type` | `desktop` | `desktop` or `mobile`. Used on first load; the toggle in the popout saves over it |
| `batchSize` | `10` | Wallpapers per fetch (1 to 10) |

## Development

```bash
pip install PySide6-Essentials   # only for the QML checks
test/run.sh
```

`test/run.sh` runs, in order:

1. manifest check (`plugin.json` fields, referenced files)
2. node unit tests for `lib/wallwidgy.js`
3. `qmllint` against stub DMS/Quickshell modules in `test/stubs/`
4. a headless run of `Wallwidgy.qml` with a mocked `Process`
5. an end-to-end replay of the exact commands the widget emits, using real `curl` against a
   local mock of the Wallwidgy API and a stub `dms`

Without PySide6 only steps 1 and 2 run.

To try it in a live shell, symlink the repo into `~/.config/DankMaterialShell/plugins/` and use
`dms ipc call plugins reload wallwidgy` after edits.

Independent community plugin, not affiliated with Wallwidgy or DankMaterialShell.

## License

MIT, see [LICENSE](LICENSE).
