# Review guide

Verdict scores questions on a Mac, and agents act on the scores. The worst failure is a score that no healthy model computed.

## Report these first

- A score or a ready state after a Metal, load or decode failure, or pending requests that hang instead of failing.
- A break of the recovery contract in `AGENTS.md`: exit codes 75 and 76, the restart limit, or an automatic write over a manual setting.
- User text, images, a token or a password in a log, a crash report or an error, or sent anywhere but the local server.
- Network sharing without the chosen sign-in, or an update, download or model file used before its signature, size or hash is checked.
- A patch in `patches/` that changes scores for a model that it does not name.
- Blocking work on the main actor, or state shared across actors without isolation.
- A setting, API field or exit code that changes without `REFERENCE.md`.

## Evidence

Give a file and line for each claim, the input or event that triggers it and the result it causes. If you did not confirm it, say so or leave it out.

## Skip

- `Package.resolved`, `CHANGELOG.md`, `version.txt`, `.release-please-manifest.json` and `assets/`.
- Whatever `Scripts/check.sh` and ci check: builds, warnings, tests, comments, file size, shellcheck and the title.
- Refactors that the pull request does not need.

Leave at most five minor or style comments per review.
