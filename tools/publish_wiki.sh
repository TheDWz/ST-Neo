#!/usr/bin/env bash
# Publishes docs/wiki/*.md to the GitHub wiki (the pages' source is the repo, so they are reviewed like code).
# Pages removed from docs/wiki are removed from the wiki too. Needs push access to the wiki repo.
set -euo pipefail
repo_dir=$(cd "$(dirname "$0")/.." && pwd)
wiki_url=${WIKI_URL:-https://github.com/TheDWz/ST-Neo.wiki.git}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git clone -q "$wiki_url" "$tmp/wiki"
find "$tmp/wiki" -maxdepth 1 -name '*.md' -delete
cp "$repo_dir"/docs/wiki/*.md "$tmp/wiki/"
cd "$tmp/wiki"
git add -A
if git diff --cached --quiet; then
	echo "wiki: nothing to publish"
	exit 0
fi
git commit -q -m "Publish from ST-Neo $(git -C "$repo_dir" rev-parse --short HEAD)"
git push -q
echo "wiki: published $(ls *.md | wc -l) pages"
