#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

usage() {
  echo "Usage: $0 <version> [--dry-run]"
  echo "Examples: $0 0.8.0 --dry-run; $0 0.8.0; $0 0.8.0-rc.1"
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage >&2
  exit 1
fi

VERSION=$1
DRY_RUN=false
if [[ $# -eq 2 ]]; then
  if [[ $2 != --dry-run ]]; then
    usage >&2
    exit 1
  fi
  DRY_RUN=true
fi

# Validate the version, including leading zeros in numeric prerelease identifiers.
node --input-type=module - "$VERSION" <<'NODE'
const version = process.argv[2];
const match = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-([\da-zA-Z-]+(?:\.[\da-zA-Z-]+)*))?$/.exec(version);
if (!match || match[4]?.split('.').some(part => /^\d+$/.test(part) && part.length > 1 && part.startsWith('0'))) {
  console.error(`Invalid version: ${version}. Use a version such as 0.8.0 or 0.8.0-rc.1.`);
  process.exit(1);
}
NODE

CURRENT_VERSION=$(node -p 'JSON.parse(require("node:fs").readFileSync("package.json", "utf8")).version')
TAG="v$VERSION"
if [[ $VERSION == "$CURRENT_VERSION" ]]; then
  echo "Version is already $VERSION." >&2
  exit 1
fi
if git show-ref --verify --quiet "refs/tags/$TAG"; then
  echo "Tag $TAG already exists." >&2
  exit 1
fi

BASE_TAG="v$CURRENT_VERSION"
if [[ $VERSION != *-* && $CURRENT_VERSION == *-* ]]; then
  # Prereleases skip changelog entries; include their commits in the stable release.
  BASE_TAG=$(git describe --tags --abbrev=0 --match 'v[0-9]*' --match '[0-9]*' --exclude '*-*' HEAD)
elif ! git rev-parse --verify --quiet "refs/tags/$BASE_TAG" >/dev/null; then
  BASE_TAG=$CURRENT_VERSION
  git rev-parse --verify "refs/tags/$BASE_TAG" >/dev/null
fi

echo "Release $CURRENT_VERSION -> $VERSION"
echo "Update package.json; create commit 'version $TAG' and annotated tag $TAG."
if [[ $VERSION == *-* ]]; then
  echo "Prerelease: skip CHANGELOG.md."
else
  echo "Release the Unreleased notes in CHANGELOG.md, comparing against $BASE_TAG."
fi
if [[ $DRY_RUN == false && -n $(git status --porcelain) ]]; then
  echo "Commit or remove uncommitted changes before releasing." >&2
  exit 1
fi

if [[ $VERSION != *-* ]]; then
  node --input-type=module - "$VERSION" "$BASE_TAG" "$DRY_RUN" <<'NODE'
import { readFileSync, writeFileSync } from 'node:fs';
const [version, base, dryRun] = process.argv.slice(2);
const path = 'CHANGELOG.md';
const changelog = readFileSync(path, 'utf8');
const marker = '<!-- new release -->';
if (!changelog.includes(marker)) throw new Error(`Missing ${marker} in ${path}`);
const header = '## [Unreleased]\n';
const start = changelog.indexOf(header);
if (start < 0) throw new Error(`Missing Unreleased section in ${path}`);
const next = changelog.indexOf('\n## ', start + header.length);
const notes = changelog.slice(start + header.length, next < 0 ? changelog.length : next).trim();
if (!notes) throw new Error(`Add release notes to the Unreleased section in ${path}`);
const date = new Date().toISOString().slice(0, 10);
const entry = `## [${version}](https://github.com/forminator/react-wire/compare/${base}...v${version}) (${date})\n\n${notes}`;
const history = next < 0 ? '' : changelog.slice(next).trimStart();
if (dryRun === 'true') console.log(`\n${entry}\n`);
else writeFileSync(path, `${changelog.slice(0, start)}${header}\n${entry}\n\n${history}`);
NODE
fi

if [[ $DRY_RUN == true ]]; then
  echo "Dry run: no files, commits, or tags changed."
  exit 0
fi

npm version "$VERSION" --no-git-tag-version --ignore-scripts --package-lock=false
git add package.json
if [[ $VERSION != *-* ]]; then
  git add CHANGELOG.md
fi
RELEASE_HEAD=$(git rev-parse HEAD)
if ! git commit -m "version $TAG"; then
  if [[ $(git rev-parse HEAD) == "$RELEASE_HEAD" ]]; then
    git restore --source="$RELEASE_HEAD" --staged --worktree -- package.json CHANGELOG.md
    echo "Release commit failed; restored package.json and CHANGELOG.md. Fix the error and retry." >&2
  else
    echo "Release commit failed and HEAD changed; inspect the repository before retrying." >&2
  fi
  exit 1
fi
if ! git tag -a "$TAG" -m "$TAG"; then
  echo "Release commit exists, but tagging failed. After fixing the error, run:" >&2
  echo "git tag -a '$TAG' '$(git rev-parse HEAD)' -m '$TAG'" >&2
  exit 1
fi

echo "Release prepared. Push the commit and tag with: git push --follow-tags"
if [[ $VERSION == *-* ]]; then
  echo "Prerelease: do not create a GitHub release with the current Publish workflow; it does not select a prerelease npm dist-tag."
else
  echo "Then create a GitHub release for $TAG to trigger npm publishing."
fi
