#!/usr/bin/env bash
# Prépare une nouvelle version de Notch Island à distribuer.
# Usage : ./release.sh 1.2.0 "Ce qui change dans cette version"
#
#  1. met à jour le numéro de version dans Resources/Info.plist (+1 au numéro de build) ;
#  2. compile l'app universelle, signée avec le certificat local, et crée build/NotchIsland.dmg ;
#  3. écrit build/latest.json, le fichier que l'app consulte pour savoir s'il y a du nouveau ;
#  4. crée le commit et l'étiquette Git « v1.2.0 » ;
#  5. envoie le code sur le dépôt privé (remote « origin ») et, si release.conf indique RELEASES_REPO,
#     publie la version sur ce dépôt public avec GitHub CLI (`gh`, ou ~/.local/bin/gh).
#     Sinon, il suffit d'héberger NotchIsland.dmg et latest.json n'importe où et de mettre
#     l'adresse de latest.json dans NIUpdateFeedURL.
#
# Les apps déjà installées n'acceptent une mise à jour que si elle est signée par le même certificat
# (« Notch Island Dev », créé par Tools/creer-certificat.sh) : garde-le, et sauvegarde-le.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${1:-}"
NOTES="${2:-}"
if [[ ! "$VERSION" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]]; then
  echo "Usage : ./release.sh 1.2.0 \"notes de version\"" >&2
  exit 1
fi
if ! security find-certificate -c "Notch Island Dev" >/dev/null 2>&1; then
  echo "✗ Certificat « Notch Island Dev » introuvable : lance d'abord Tools/creer-certificat.sh" >&2
  exit 1
fi
if [[ -n "$(git status --porcelain)" ]]; then
  echo "✗ Il reste des modifications non enregistrées dans Git : fais un commit avant de publier." >&2
  exit 1
fi

PLIST=Resources/Info.plist
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$PLIST")
BUILD=$((BUILD + 1))
/usr/libexec/PlistBuddy -c "Set CFBundleShortVersionString $VERSION" "$PLIST"
/usr/libexec/PlistBuddy -c "Set CFBundleVersion $BUILD" "$PLIST"
echo "▸ Version $VERSION (build $BUILD)"

bash build.sh --universal --dmg

# Dépôt public qui héberge les versions (le code peut rester privé) : release.conf → RELEASES_REPO=compte/NotchIsland
RELEASES_REPO=""
[[ -f release.conf ]] && source release.conf
GH="$(command -v gh || true)"
[[ -z "$GH" && -x "$HOME/.local/bin/gh" ]] && GH="$HOME/.local/bin/gh"

if [[ -n "$RELEASES_REPO" ]]; then
  DOWNLOAD="https://github.com/$RELEASES_REPO/releases/download/v$VERSION/NotchIsland.dmg"
  PAGE="https://github.com/$RELEASES_REPO/releases/tag/v$VERSION"
else
  BASE="${UPDATE_BASE_URL:-https://example.com/notchisland}"
  DOWNLOAD="$BASE/NotchIsland.dmg"
  PAGE="$BASE/"
fi

/usr/bin/python3 - "$VERSION" "$DOWNLOAD" "$PAGE" "$NOTES" > build/latest.json <<'PY'
import json, sys
version, download, page, notes = sys.argv[1:5]
print(json.dumps({"version": version, "download": download, "url": page, "notes": notes},
                 ensure_ascii=False, indent=2))
PY
echo "✓ build/latest.json"

git add "$PLIST"
git commit -q -m "Version $VERSION"
git tag "v$VERSION"
echo "✓ Commit et étiquette v$VERSION"

if git remote get-url origin >/dev/null 2>&1; then
  git push -q origin HEAD "v$VERSION"
  echo "✓ Code envoyé sur le dépôt privé"
fi

# Le code part avant la version : l'étiquette publique pointe ainsi sur le code de cette version.
if [[ -n "$RELEASES_REPO" ]]; then
  bash Tools/publier-source.sh
fi

if [[ -n "$RELEASES_REPO" && -n "$GH" ]]; then
  "$GH" release create "v$VERSION" build/NotchIsland.dmg build/latest.json \
    --repo "$RELEASES_REPO" --title "Notch Island $VERSION" --notes "${NOTES:-Notch Island $VERSION}"
  echo "✓ Version publiée : $PAGE"
else
  echo "→ À héberger : build/NotchIsland.dmg et build/latest.json (adresse attendue : $DOWNLOAD)"
fi
