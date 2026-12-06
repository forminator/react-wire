# Releasing

<!-- Keep this file short: only essential commands and steps for each release. -->

Update `CHANGELOG.md` under `Unreleased` and commit all changes.
Replace `0.8.0` with the new version:

```sh
pnpm check
pnpm test:package

./release.sh 0.8.0
git push --follow-tags

npm login # if not already logged in
npm publish --tag latest
```

For prereleases, use a version like `0.8.0-rc.1` and publish with `--tag next`.
