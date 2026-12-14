#!/usr/bin/env bash
# Arquiva a app iOS, assina-a (assinatura automática gerida pela Apple, com a
# chave da API da App Store Connect) e envia-a para a App Store Connect, onde
# fica disponível no TestFlight. Usa as variáveis APPLE_TEAM_ID,
# APP_STORE_CONNECT_KEY_ID, APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_KEY_P8 e NUMERO.
set -euo pipefail

trabalho="${RUNNER_TEMP:-$(mktemp -d)}"
chave="$trabalho/AuthKey_${APP_STORE_CONNECT_KEY_ID}.p8"
printf '%s\n' "$APP_STORE_CONNECT_KEY_P8" > "$chave"
autenticacao=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$chave"
  -authenticationKeyID "$APP_STORE_CONNECT_KEY_ID"
  -authenticationKeyIssuerID "$APP_STORE_CONNECT_ISSUER_ID"
)

# Gera a configuração do Flutter (dart-defines, número de compilação) e os Pods.
flutter build ios --release --config-only --build-number="$NUMERO" --dart-define-from-file=ambiente/producao.json

opcoes="$trabalho/ExportOptions.plist"
cp ios/ExportOptions.plist "$opcoes"
/usr/libexec/PlistBuddy -c "Add :teamID string $APPLE_TEAM_ID" "$opcoes"
/usr/libexec/PlistBuddy -c "Add :destination string upload" "$opcoes"

cd ios
xcodebuild -workspace Runner.xcworkspace -scheme Runner -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$trabalho/Runner.xcarchive" \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" CODE_SIGN_STYLE=Automatic \
  "${autenticacao[@]}" archive

xcodebuild -exportArchive -archivePath "$trabalho/Runner.xcarchive" \
  -exportOptionsPlist "$opcoes" -exportPath "$trabalho/exportado" \
  "${autenticacao[@]}"

echo "::notice::Compilação $NUMERO enviada para a App Store Connect. Aparece no TestFlight depois de processada (10–30 min)."
