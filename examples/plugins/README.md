# Glowline Script Plugins

Glowline can run any executable script placed in:

```
~/Library/Application Support/Glowline/plugins/
```

Plugins are disabled by default for safety. Enable them in **Settings > Sources** or from the CLI:

```bash
glowline sources enable plugins
```

## Installing an Example

```bash
mkdir -p "$HOME/Library/Application Support/Glowline/plugins"
cp examples/plugins/uptime-load.sh "$HOME/Library/Application Support/Glowline/plugins/"
chmod +x "$HOME/Library/Application Support/Glowline/plugins/uptime-load.sh"
```

## Header Directives

Place optional directives in the first 12 lines of a script:

- `# glowline-name: custom-name` sets the plugin name and `plugin.<name>` source identifier.
- `# glowline-interval: 30` sets the refresh interval in seconds (clamped between 5 and 3600, default 30).
- `# glowline-zone: left|center|right` sets the default pill zone for plain text output.

## Output Format

Each non-empty line printed to stdout is parsed independently:

- Valid Glowline JSON commands (for example `{"op":"pill",...}` or `{"op":"strip",...}`) are sent as-is.
- Any other non-empty line becomes an `info` pill under source `plugin.<name>` in the plugin's default zone.
- Empty output clears any active pills from that plugin.
- Scripts have a hard 10-second execution timeout.

## Included Examples

- `git-branch.sh`: Shows the active Git branch and dirty marker for `GLOWLINE_GIT_DIR` (or current directory).
- `now-playing.sh`: Shows the active Spotify or Apple Music track without launching either app.
- `docker-count.sh`: Emits a JSON pill showing the number of running Docker containers.
- `uptime-load.sh`: Displays the macOS 1-minute load average via `sysctl`.
