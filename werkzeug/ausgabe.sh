#!/bin/sh
# Legt Protokolle und Bilder des letzten Laufs auf den Zweig "bau-ausgabe". Dort liegt immer nur der neueste Stand.
set -e
d=$(mktemp -d)
for f in "$@"; do [ -e "$f" ] && cp "$f" "$d/"; done
cd "$d"
echo "Lauf $GITHUB_RUN_NUMBER, Commit $GITHUB_SHA" > lauf.txt
git init -q
git checkout -q -b bau-ausgabe
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -A
git commit -q -m "Ausgabe von Lauf $GITHUB_RUN_NUMBER"
git push -q -f "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY.git" bau-ausgabe
