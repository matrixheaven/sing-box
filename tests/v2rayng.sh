#!/usr/bin/env bash
# Exercise the output helpers without running the installer or making network calls.
set -eo pipefail
cd "$(dirname "$0")/.."
source <(sed -n '
  /^is_quicktunnel_domain() {/,/^}/p
  /^dynamic_meta_write() {/,/^}/p
  /^write_v2rayng_subscription() {/,/^}/p
  /^v2rayng_subscription() {/,/^}/p
  /^generate_render_script() {/,/^RENDER_SCRIPT_EOF$/p
  /^RENDER_SCRIPT_EOF$/,/^}/ { /^RENDER_SCRIPT_EOF$/!p; }
' sing-box.sh)
WORK_DIR=$(mktemp -d)
trap 'rm -rf "$WORK_DIR"' EXIT
text() { printf '%s' "$1"; }
printf '%s\n' '#!/usr/bin/env bash' 'echo "QR=$1"' > "$WORK_DIR/qrencode"
chmod +x "$WORK_DIR/qrencode"
SUB_OUT_DIR="$WORK_DIR"
write_v2rayng_subscription $'-----\nvless://one\nv2rayn://custom/abc\nss://two\n#note\nvmess://three'
[[ "$(cat "$WORK_DIR/v2rayng")" == $'vless://one\nss://two\nvmess://three' ]]
UUID_CONFIRM=sample
IS_ARGO=is_argo
ARGO_DOMAIN=example.trycloudflare.com
SUBSCRIBE_ADDRESS=http://192.0.2.1:8080
check_link() {
  local result url="https://$ARGO_DOMAIN/sample/v2rayng"
  result=$(v2rayng_subscription)
  grep -Fxq "$url" <<< "$result"
  grep -Fxq "QR=$url" <<< "$result"
  [[ "$result" != *http://* ]]
}
check_link
[[ "$(v2rayng_subscription)" == *229* ]]

# A Quick Tunnel forwards downloads only. Do not use its hostname for direct nodes.
check_system_ip() { WAN4=192.0.2.1; WAN6=''; }
DYNAMIC_SUBSCRIBE_DIR="$WORK_DIR/dynamic"
DYNAMIC_META_FILE="$DYNAMIC_SUBSCRIBE_DIR/meta.env"
DYNAMIC_RENDER_SCRIPT="$DYNAMIC_SUBSCRIBE_DIR/render.sh"
dynamic_meta_write
generate_render_script
mkdir -p "$DYNAMIC_SUBSCRIBE_DIR/templates"
printf '%s\n' 'vless://sample@__SB_DYNAMIC_HOST__:443' | base64 > "$DYNAMIC_SUBSCRIBE_DIR/templates/v2rayn"
response=$(CLIENT_HOST="$ARGO_DOMAIN" DYNAMIC_DIR="$DYNAMIC_SUBSCRIBE_DIR" SUB_FORMAT=v2rayn bash "$DYNAMIC_RENDER_SCRIPT")
[[ "$(tail -1 <<< "$response" | base64 -d)" == 'vless://sample@192.0.2.1:443' ]]

printf '%s\n' 'vless://sample@__SB_DYNAMIC_HOST__:443' > "$DYNAMIC_SUBSCRIBE_DIR/templates/v2rayng"
response=$(CLIENT_HOST="$ARGO_DOMAIN" DYNAMIC_DIR="$DYNAMIC_SUBSCRIBE_DIR" SUB_FORMAT=v2rayng bash "$DYNAMIC_RENDER_SCRIPT")
[[ "$(tail -1 <<< "$response")" == 'vless://sample@192.0.2.1:443' ]]

ARGO_DOMAIN=tunnel.example.org
SUBSCRIBE_ADDRESS="https://$ARGO_DOMAIN"
check_link
[[ "$(v2rayng_subscription)" != *229* ]]
write_v2rayng_subscription 'v2rayn://custom/abc'
[[ ! -s "$WORK_DIR/v2rayng" ]]
rm "$WORK_DIR/qrencode"
[[ "$(v2rayng_subscription)" == *"https://$ARGO_DOMAIN/sample/v2rayn" ]]
IS_ARGO=no_argo
ARGO_DOMAIN=stale.trycloudflare.com
SUBSCRIBE_ADDRESS=http://192.0.2.1:8080
result=$(v2rayng_subscription)
[[ "$result" == *230* && "$result" != *://* ]]
echo 'v2rayNG subscription checks passed'
