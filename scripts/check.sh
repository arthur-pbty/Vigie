#!/usr/bin/env bash
# Vérifications locales, sans Xcode (Linux ou macOS, Swift 6 ou plus) :
#   1. format  : `swift format lint --strict` avec la configuration .swift-format ;
#   2. syntaxe : chaque fichier Swift est analysé par le compilateur ;
#   3. cœur    : compilation et tests du paquet SwiftPM (Sources/Domain et Sources/Kuma).
#
# La compilation iOS complète (SwiftUI, WidgetKit, Keychain) demande Xcode :
# elle est faite par Codemagic (codemagic.yaml), avec les tests iOS.
#
# Pour corriger le format : swift format format -i -r Sources Shared Widget Tests
set -euo pipefail
cd "$(dirname "$0")/.."

dirs=(Sources Shared Widget Tests)

echo "▸ Format"
swift format lint --strict -r "${dirs[@]}"

echo "▸ Syntaxe"
status=0
while IFS= read -r -d '' file; do
    if ! swiftc -frontend -parse "$file" >/dev/null; then
        echo "  erreur de syntaxe : $file"
        status=1
    fi
done < <(find "${dirs[@]}" -name '*.swift' -print0)
if [ "$status" -ne 0 ]; then
    exit "$status"
fi

echo "▸ Tests du cœur"
swift test

echo "✔ Vérifications locales réussies"
