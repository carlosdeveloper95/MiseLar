#!/usr/bin/env bash
# Cria ambiente/producao.json a partir dos segredos SUPABASE_URL e
# SUPABASE_PUBLISHABLE_KEY. Sem eles, usa valores de exemplo: o build serve só
# para confirmar que compila (e o workflow não o envia para as lojas).
set -euo pipefail
mkdir -p ambiente
if [ -n "${SUPABASE_URL:-}" ] && [ -n "${SUPABASE_PUBLISHABLE_KEY:-}" ]; then
  url="$SUPABASE_URL"; chave="$SUPABASE_PUBLISHABLE_KEY"
  echo "TEM_PRODUCAO=1" >> "${GITHUB_ENV:-/dev/null}"
else
  echo "::warning::Sem SUPABASE_URL/SUPABASE_PUBLISHABLE_KEY: build de verificação, não vai para as lojas."
  url="https://exemplo.supabase.co"; chave="sem-chave"
  echo "TEM_PRODUCAO=0" >> "${GITHUB_ENV:-/dev/null}"
fi
python3 - "$url" "$chave" > ambiente/producao.json <<'PY'
import json, sys
print(json.dumps({"SUPABASE_URL": sys.argv[1], "SUPABASE_PUBLISHABLE_KEY": sys.argv[2]}, indent=2))
PY
