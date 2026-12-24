# Scratch releases

## Install on Ubuntu

Download the AppImage from [GitHub Releases](https://github.com/zolting/scratch/releases). Choose **Scratch-x86_64.AppImage** for Intel or AMD PCs and **Scratch-arm64.AppImage** for ARM64. If in doubt, run `uname -m`. The result `aarch64` means ARM64.

In Files, open Properties for the download, enable executable access, then open it. Choose **Install** to add Scratch to Applications for your account. **Run once** leaves the executable where you downloaded it. The install prompt uses Zenity and appears only when no installed copy exists. Without Zenity, run the AppImage from a writable location.

The AppImage bundles Scratch and wgpu-native. It expects a recent Ubuntu desktop with GTK 3, Vulkan, FUSE, Python 3 and OpenSSL 3. It does not require Blood or administrator rights to update. Source builds and the macOS zip do not run this Linux updater.

## Updates

Open **Settings → General → Software updates**. Scratch checks at startup and every 24 hours while running. You can disable background checks and automatic downloads independently. **Check for updates** works with background checks off. A manual check contacts GitHub. Library contents are never included.

- **Stable** tracks published version tags. **Nightly** tracks successful pushes to `dev`, which may arrive more than once per day. A new installation defaults to the channel of the file you downloaded.
- **Later** dismisses the current offer for this session. You can return to General to install. **Update and restart** asks Scratch to save the current note and workspace before it exits.
- Downloads are full AppImages. The launcher verifies a signed manifest against the public key shipped in the running AppImage, then checks the SHA-256 digest for the machine’s architecture. This protects subsequent updates. Get the first build from the official repository.
- The previous executable remains beside the current one as `Scratch.AppImage.previous` for a standard install. If the new process exits before presenting its first window, the launcher restores the old executable and starts it again. This does not roll back notes or protect against a hung process.
- Installed files and update preferences live under `~/.local/share/scratch/`. The launcher entry is `~/.local/share/applications/scratch-blood.desktop`. The library stays at `~/.scratch-blood.json` and its adjacent files unless overridden by `SCRATCH_FILE`.

## Publish

Use `dev` for integration and `main` for stable releases. Pushes to `dev` produce a GitHub prerelease named `nightly-<workflow run number>`. Pull requests and manual workflow runs build and test without publishing. The release job waits for both Linux architectures and macOS. The macOS zip is ad hoc signed, without Apple notarization.

After reviewing and merging `dev` into `main`, tag the desired main commit with a new, increasing version. For example, for version 0.2.0 run

```sh
git fetch origin main
git tag -a v0.2.0 origin/main -m 'Scratch 0.2.0'
git push origin v0.2.0
```

The workflow verifies ancestry, signs `update.json` with the repository secret `SCRATCH_UPDATE_KEY` and verifies `update.sig` with [the pinned public key](../packaging/linux/update.pub) before publishing. Keep the Ed25519 private key backed up outside Git. Replacing the public key requires a migration signed by the old key. Limit write access to trusted maintainers who can publish software. Review workflow changes before merging them.

To run the launcher tests locally, run `python3 -B -m unittest discover -s packaging/linux` with OpenSSL 3 available. To package a locally compiled Linux binary, install squashfs-tools and wget and run `bash packaging/linux/build.sh nightly-0 Nightly` from the repository root. The output is in `dist/`. Use a disposable home and library for testing automatic updates.
