#!/bin/bash
# get_dvwa_token.sh
# Obtém o token CSRF da página de login do DVWA e os cookies de sessão,
# necessários para montar o ataque de força bruta no formulário web.
#
# Uso: ./get_dvwa_token.sh <IP_DVWA>

DVWA_IP="$1"

if [ -z "$DVWA_IP" ]; then
  echo "Uso: $0 <IP_DVWA>"
  exit 1
fi

echo "[*] Buscando cookie de sessão e token CSRF em http://$DVWA_IP/login.php ..."

RESPONSE=$(curl -s -c cookies.txt "http://$DVWA_IP/login.php")

TOKEN=$(echo "$RESPONSE" | grep -oP "user_token' value='\K[^']+")
PHPSESSID=$(grep PHPSESSID cookies.txt | awk '{print $7}')

echo "[+] PHPSESSID: $PHPSESSID"
echo "[+] user_token: $TOKEN"
echo
echo "Use esses valores no comando do Medusa/Hydra (o token muda a cada requisição,"
echo "então pode ser necessário repetir esse passo ou usar um módulo que leia o token dinamicamente)."
