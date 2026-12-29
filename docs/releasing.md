# Prepare a release

The published **v0.26.0-beta.1** downloads and [tagged source](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/tree/v0.26.0-beta.1) keep their original layout. Use a new version and a new tag for the next release.

Building and publishing are maintainer tasks. Artists can install either ZIP directly in Godot without Python.

## Validate the source

1. Run [both language suites and the portable test](structure.md#run-checks-on-windows) on the exact intended integration commit. Check the status of the working tree and review any skipped checks.
2. Update `addons/atelier/plugin.cfg`, the download links in the root README and [release notes](release-notes.md). Use a version such as `X.Y.Z-alpha.N`, `X.Y.Z-beta.N`, `X.Y.Z-rc.N` or `X.Y.Z`.
3. Prepare the candidate from the reviewed committed tree. Do not copy uncommitted artwork or local files into the release. Keep test fixtures, development launchers, local reports and raw source art on their respective development or local paths. Review `git diff --cached --stat` and `git diff --cached --check`. GitHub source archives include every tracked file in the tag.
4. Review screenshots, embedded audio and newly added art before publication. Confirm the tested commit and run the following commands in its root with Python 3.10 or later.

```powershell
python tools/check_layout.py
python tools/build_beta.py --ref HEAD
Get-FileHash -Algorithm SHA256 .\dist\candidate\*.zip
```

## Verify both downloads

The script builds from committed Git content and checks archive contents. Git is required for maintainers; artists installing the ZIPs do not need it. Compare both hashes with `dist/candidate/SHA256SUMS.txt`. A second build in the same environment should match. Keep previously published files separate.

Enable the plugin ZIP in a blank project. Extract the test project ZIP elsewhere. Try [Tie, Mole and Sleeve](beta-tests.md), check the editor in both languages and inspect the output after **F5**. Click the eye in Layers and verify that Undo restores visibility.

## Publish after review

[Draft a release](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/new) with a fresh `v<version>` tag on the tested commit. Attach the plugin ZIP, test project ZIP and SHA256SUMS.txt from the same build. Mark alpha, beta and RC builds as pre-releases. Verify the final links, target and file hashes. Keep older tags and their attachments intact.
