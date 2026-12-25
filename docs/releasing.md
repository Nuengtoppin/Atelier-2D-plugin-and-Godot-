# Build and publish a beta

These steps apply to a **source checkout**. The two download archives are for installation and testing. The build script has no upload step.

## Prepare a candidate

1. Start a branch from the intended base. Check `git status --short`. Keep local files outside the release tree. Generated archives go in `dist/`.
2. Set `version` in `addons/atelier/plugin.cfg`, then update the root README and [release notes](release-notes.md). This candidate uses **0.26.0-beta.1**, with Git tag **v0.26.0-beta.1**.
3. Review all new art, source fixtures, screenshots and embedded audio before pushing to a public repository. GitHub’s auto-generated source archives include the entire tagged tree. The two custom ZIPs contain a smaller selection.
4. Build the two ZIPs from the root of the tagged source tree with the commands below. This release tree includes the build script, the add-on, the English documentation and the sample project. The full development test harness and its fixtures stay outside the release tree.

```powershell
python scripts/build_beta.py
Get-FileHash -Algorithm SHA256 .\dist\*.zip
```

Python 3.10 or later is sufficient. Compare the hashes with `dist/SHA256SUMS.txt`. Build twice with the same Python environment to check that the files are repeatable.

Extract the plugin ZIP into a blank project and enable Atelier. Extract the test project ZIP elsewhere and follow [the two beta tests](beta-tests.md). Check the editor in both languages and view the output after **F5**. Click the eye in Layers and verify that Undo restores visibility.

## Prepare the GitHub release

1. Review the diff, stage only reviewed source and assets, and run `git diff --cached --check`. Commit the tested snapshot. Push your branch, open a pull request and merge it after review, or choose the exact reviewed commit as your release target.
2. Rebuild from that commit. Open [Draft a new release](https://github.com/Nuengtoppin/Atelier-2D-plugin-and-Godot-/releases/new). Create the tag **v0.26.0-beta.1** on the tested commit. Use **Atelier 2D v0.26.0-beta.1** as the title and copy the body of [release-notes.md](release-notes.md).
3. Attach `Atelier2D-0.26.0-beta.1-plugin.zip`, `Atelier2D-0.26.0-beta.1-test-project.zip` and `SHA256SUMS.txt` from `dist/`. Check **Set as a pre-release**. Save a draft and review its target, files, links and public artwork before publishing.
4. For a correction after publishing, increment the beta number and cut a new tag. Keep the existing download and checksum pair intact.

See [GitHub’s release instructions](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository). The repository uses relative Markdown links and images. GitHub Pages is optional.
