#!/usr/bin/env bash
set -euo pipefail

# Bump version for all packages.
# Usage: ./scripts/bump-version.sh <major|minor|patch>

if [ $# -ne 1 ]; then
  echo "Usage: $0 <major|minor|patch>" >&2
  exit 1
fi

BUMP_TYPE="$1"
if [[ "$BUMP_TYPE" != "major" && "$BUMP_TYPE" != "minor" && "$BUMP_TYPE" != "patch" ]]; then
  echo "Error: argument must be 'major', 'minor', or 'patch'" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Collect all package versions and verify they are identical
VERSIONS=()
for toml in "$REPO_ROOT"/packages/*/pyproject.toml; do
  VER=$(grep -m1 '^version' "$toml" | sed 's/.*"\(.*\)".*/\1/')
  VERSIONS+=("$VER")
done

CURRENT="${VERSIONS[0]}"
for v in "${VERSIONS[@]}"; do
  if [ "$v" != "$CURRENT" ]; then
    echo "Error: version mismatch across packages. Found '$v' and '$CURRENT'." >&2
    echo "Please align all versions manually before bumping." >&2
    exit 1
  fi
done

# Parse semver
IFS='.' read -r MAJOR MINOR PATCH <<< "$CURRENT"

case "$BUMP_TYPE" in
  major) MAJOR=$((MAJOR + 1)); MINOR=0; PATCH=0 ;;
  minor) MINOR=$((MINOR + 1)); PATCH=0 ;;
  patch) PATCH=$((PATCH + 1)) ;;
esac

NEW_VERSION="${MAJOR}.${MINOR}.${PATCH}"
NEW_UPPER="${MAJOR}.$((MINOR + 1)).0"

echo "Bumping: $CURRENT -> $NEW_VERSION ($BUMP_TYPE)"
echo ""

# Update version and dependency range in all packages
for toml in "$REPO_ROOT"/packages/*/pyproject.toml; do
  PKG=$(basename "$(dirname "$toml")")
  sed -i '' "s/^version = \".*\"/version = \"$NEW_VERSION\"/" "$toml"
  # Update db-test-helpers dependency range (only present in adapter packages, not core)
  sed -i '' "s/\"db-test-helpers>=.*,<.*\"/\"db-test-helpers>=$NEW_VERSION,<$NEW_UPPER\"/" "$toml"
  echo "  $PKG: updated"
done

echo ""
echo "Running uv lock..."
(cd "$REPO_ROOT" && uv lock)

echo ""
echo "Done. All packages updated to $NEW_VERSION"
