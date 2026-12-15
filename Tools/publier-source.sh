#!/bin/bash
# Publie une copie du code sur le dépôt public (release.conf → RELEASES_REPO), sans l'historique du dépôt privé.
# Le dépôt public reçoit un seul commit par publication, signé du pseudo GitHub (adresse « noreply »).
#
# Disposition du dépôt public : la page de présentation à la racine (README.md, index.html, images/),
# le README du développeur renommé BUILD.md, et le code tel quel. Les notes internes ne partent pas.
#
#   bash Tools/publier-source.sh              # publie l'état du dernier commit
#   bash Tools/publier-source.sh --apercu     # prépare la copie et l'affiche, sans rien envoyer
set -euo pipefail
cd "$(dirname "$0")/.."

# Fichiers du dépôt privé qui ne sont jamais publiés.
PRIVES=(CLAUDE.md promo .claude)

APERCU=0
[[ "${1:-}" == "--apercu" ]] && APERCU=1

RELEASES_REPO=""
[[ -f release.conf ]] && source release.conf
[[ -n "$RELEASES_REPO" ]] || { echo "✗ release.conf n'indique pas RELEASES_REPO" >&2; exit 1; }

if [[ -n "$(git status --porcelain)" ]]; then
  echo "✗ Des changements ne sont pas commités : seul le dernier commit est publié. Commite d'abord." >&2
  exit 1
fi

NOM="$(git config user.name || true)"
ADRESSE="$(git config user.email || true)"
if [[ -z "$NOM" || "$ADRESSE" != *@users.noreply.github.com ]]; then
  echo "✗ L'auteur Git doit être le pseudo GitHub avec son adresse « noreply » (actuel : $NOM <$ADRESSE>)." >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/src"
git archive HEAD | tar -x -C "$TMP/src"

for chemin in "${PRIVES[@]}"; do rm -rf "$TMP/src/$chemin"; done
mv "$TMP/src/README.md" "$TMP/src/BUILD.md"
mv "$TMP/src/presentation/README.md" "$TMP/src/README.md"
mv "$TMP/src/presentation/index.html" "$TMP/src/index.html"
mv "$TMP/src/presentation/images" "$TMP/src/images"
rmdir "$TMP/src/presentation"

# Dernier filet : aucune adresse personnelle ni chemin de la machine dans ce qui part.
if grep -rIlE '@(gmail|icloud|outlook|hotmail|yahoo)\.|/Users/[A-Za-z0-9._-]+/' "$TMP/src" >/dev/null; then
  echo "✗ Adresse personnelle ou chemin /Users/… trouvé dans :" >&2
  grep -rIlE '@(gmail|icloud|outlook|hotmail|yahoo)\.|/Users/[A-Za-z0-9._-]+/' "$TMP/src" | sed "s|$TMP/src/|   |" >&2
  exit 1
fi

if [[ $APERCU == 1 ]]; then
  (cd "$TMP/src" && find . -type f | sed 's|^\./||' | sort)
  exit 0
fi

git clone -q "https://github.com/$RELEASES_REPO.git" "$TMP/public"
find "$TMP/public" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cp -R "$TMP/src/." "$TMP/public/"

cd "$TMP/public"
git add -A
if git diff --cached --quiet; then
  echo "✓ Le dépôt public est déjà à jour"
  exit 0
fi
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
git -c user.name="$NOM" -c user.email="$ADRESSE" commit -q -m "Source code of Notch Island $VERSION"
git push -q origin HEAD
echo "✓ Code publié sur https://github.com/$RELEASES_REPO ($(git rev-parse --short HEAD))"
