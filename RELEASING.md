# Releasing

Keep user-visible changes in the `Unreleased` section of `CHANGELOG.md`,
including any breaking changes. Review and commit the notes before releasing.

Run the checks and package consumer tests, then preview the release:

```sh
pnpm check
pnpm test:package
./release.sh 0.8.0 --dry-run
```

With a clean working tree, prepare the release:

```sh
./release.sh 0.8.0
```

The script updates `package.json` using `npm version`, moves the `Unreleased`
notes into a dated release section with a comparison link, and leaves a new
empty `Unreleased` section. It creates a `version v0.8.0` commit and annotated
`v0.8.0` tag. Stable releases require nonempty release notes.

Prereleases such as `0.8.0-rc.1` update the version and create a commit and tag,
but leave the changelog untouched. Their notes stay under `Unreleased` until the
stable release. Dry runs make no changes.

Push the commit and tag with `git push --follow-tags`. For stable versions, create
a GitHub release for the tag to publish the package to npm.

Do not create a GitHub release for prereleases with the current Publish workflow:
it does not select a prerelease npm dist-tag such as `next` and may target `latest`.

If the release commit fails without changing `HEAD`, the script restores the
release files so you can fix the error and retry. If tagging fails after the
commit succeeds, it prints a command to tag that specific commit.
