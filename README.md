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
- Thumbnails are the full image, downscaled on decode.

## Settings

| Key | Default | Meaning |
| --- | --- | --- |
| `baseUrl` | `https://wallwidgy.app` | Wallwidgy deployment to query |
| `downloadDir` | DMS cycling folder, else current wallpaper's folder, else `~/Pictures` | Where applied wallpapers are saved |
| `type` | `desktop` | `desktop` or `mobile` |
| `batchSize` | `10` | Wallpapers per fetch (1 to 10) |

## Development

```bash
node --test "test/*.test.js"      # pure logic tests
```

Symlink the repo into `~/.config/DankMaterialShell/plugins/` and use
`dms ipc call plugins reload wallwidgy` after edits.

Independent community plugin, not affiliated with Wallwidgy or DankMaterialShell.
