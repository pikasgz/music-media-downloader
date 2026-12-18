# Music Media Downloader

Download tracks from Spotify with SpotDL and retrieve music videos for an existing local music library from YouTube.

## Features

- Download Spotify tracks, playlists, albums, or search results as MP3 files.
- Scan the existing Music directory recursively for MP3 files.
- Read artist and title from ID3 tags and search YouTube for a matching video.
- Skip repeated tracks and videos that have already been downloaded.
- Detect existing MP3 and video files directly in their destination directories; no download history is required.

## Installation

Install the command and its dependencies:

```bash
sudo ./install.sh
```

The installer uses APT to install Python 3, `python3-venv`, FFmpeg, `xdg-user-dirs`, and `id3v2`. SpotDL and yt-dlp are installed in the isolated virtual environment at `/opt/music-media-downloader/venv`; system Python is not modified. The installer also downloads Deno into the application directory because yt-dlp requires a JavaScript runtime for full YouTube support. If Deno cannot be downloaded, installation continues with a warning.

Every APT package newly installed during setup is recorded. Packages already present are not recorded or removed. Re-running the installer reuses the virtual environment and upgrades SpotDL only when a newer compatible release is available. The installer migrates the previous `spotify-music-downloader` installation and removes its legacy command.

## Usage

Download a Spotify URL or search query:

```bash
music-media-downloader "https://open.spotify.com/playlist/..."
music-media-downloader "artist - track"
```

Without an argument, the command prompts for a Spotify URL or search query.

Scan the existing music library and download missing videos:

```bash
music-media-downloader --video
```

Video mode does not use SpotDL to process songs. It uses the isolated yt-dlp executable installed alongside SpotDL. It scans MP3 files under the configured Music directory, reads artist and title ID3 tags, searches YouTube, and downloads the first result to the configured Videos directory. FFmpeg merges separate video and audio streams. Files without both tags are skipped.

Repeated artist/title pairs and YouTube video IDs are processed only once per run. Existing videos are detected by the 11-character YouTube ID in their output filename. Existing MP3 files are detected by SpotDL using `--scan-for-songs --overwrite skip`. Both checks use the files already present in the destination directories; no history or archive files are created or required. Existing MP3 files should retain their ID3 metadata for reliable duplicate detection.

## Dependencies

Dependencies are installed automatically by `install.sh`:

| Dependency | Used for |
| --- | --- |
| Python 3 and `python3-venv` | SpotDL runtime and isolated environment |
| SpotDL | Spotify downloads; installed inside the application venv |
| `xdg-user-dirs` | Resolving Music and Videos directories |
| `id3v2` | Reading MP3 artist/title tags in video mode |
| `yt-dlp` | Searching and downloading YouTube videos; installed in the application virtual environment as a SpotDL dependency |
| Deno | JavaScript runtime used by yt-dlp for full YouTube support; managed inside the application directory |
| FFmpeg | Merging separate video and audio streams |

## Uninstallation

Run:

```bash
sudo ./uninstall.sh
```

The uninstaller removes the application command, virtual environment, application state, the invoking user's SpotDL configuration/cache (`~/.config/spotdl` and `~/.spotdl`), and any obsolete video archive from older versions. It also recognizes and removes files from the previous `spotify-music-downloader` installation. Run it with `sudo` so it can identify the invoking user. It attempts to remove newly installed APT packages only when APT confirms that doing so will not remove software outside this application's recorded package set. Python 3 and its runtime packages are always retained, as are packages still required by other software. It does not run a global `apt autoremove`.

Downloaded music and videos are preserved.
