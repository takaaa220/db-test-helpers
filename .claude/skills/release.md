# Release

Guide the release workflow for this project.

Trigger: "リリース", "release", "バージョンアップ"

## Flow

### Step 1: Generate release notes

Check the diff since the last release and generate release notes.

```bash
LAST_TAG=$(git describe --tags --abbrev=0)
git log "$LAST_TAG"..HEAD --oneline
```

Create a bulleted list of changes from the diff and ask the user to confirm.

### Step 2: Determine bump type

Propose major/minor/patch based on the changes and ask the user for approval via AskUserQuestion.

- Breaking changes: major
- New features: minor
- Bug fixes / improvements only: patch

### Step 3: Bump version

```bash
./scripts/bump-version.sh <major|minor|patch>
```

### Step 4: Commit + push

1. Commit changes: `chore: bump version to <new version>`
2. Push to main

### Step 5: Create release

1. Create a GitHub release with `gh release create v<new version>` (use the release notes as body)
2. Inform the user that release.yaml will automatically publish to PyPI
