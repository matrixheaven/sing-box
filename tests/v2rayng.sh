#!/usr/bin/env bash
# Exercise the output helpers without running the installer or making network calls.
set -eo pipefail
cd "$(dirname "$0")/.."
source <(sed -n '
  /^is_quicktunnel_domain() {/,/^}/p
  /^dynamic_meta_write() {/,/^}/p
  /^write_v2rayng_subscription() {/,/^}/p
  /^fixed_download_address() {/,/^}/p
  /^ip_https_address() {/,/^}/p
  /^subscription_pair() {/,/^}/p
  /^client_subscriptions() {/,/^}/p
  /^write_provider_files() {/,/^}/p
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
DIRECT_ADDRESS=http://192.0.2.1:8080
SUBSCRIBE_ADDRESS="$DIRECT_ADDRESS"
IP_HTTPS_ADDRESS=''
CF_ADDRESS="https://$ARGO_DOMAIN"
check_link() {
  local result url="https://$ARGO_DOMAIN/sample/v2rayng"
  result=$(v2rayng_subscription)
  grep -Fxq "$url" <<< "$result"
  grep -Fxq "QR=$url" <<< "$result"
  grep -Fxq "$DIRECT_ADDRESS/sample/v2rayng" <<< "$result"
}
check_link
links=$(client_subscriptions)
[[ "$links" == *229* ]]
for path in v2rayng v2rayn clash2 concord2 throne shadowrocket sing-box qr; do
  grep -Fxq "$CF_ADDRESS/sample/$path" <<< "$links"
  grep -Fxq "$DIRECT_ADDRESS/sample/$path" <<< "$links"
done
grep -Fxq "$CF_ADDRESS/sample/clash-cf" <<< "$links"
grep -Fxq "$DIRECT_ADDRESS/sample/concord" <<< "$links"
# Only show HTTPS when the local service and its origin both match.
SERVER_IP_1=192.0.2.1
systemctl() { [[ "$*" == 'is-active --quiet sb-ip-https.service' && "$active" == yes ]]; }
config="$WORK_DIR/ip.server"
echo "sub_filter '$DIRECT_ADDRESS/' 'https://$SERVER_IP_1/';" > "$config"
active=no
if ip_https_address "$config"; then exit 1; fi
active=yes
if DIRECT_ADDRESS=http://192.0.2.1:9000 ip_https_address "$config"; then exit 1; fi
IP_HTTPS_ADDRESS=$(ip_https_address "$config")
[[ "$IP_HTTPS_ADDRESS" == https://192.0.2.1 ]]
links=$(client_subscriptions)
for path in v2rayng v2rayn clash concord clash2 concord2 throne shadowrocket sing-box; do
  grep -Fxq "$IP_HTTPS_ADDRESS/sample/$path" <<< "$links"
done
[[ $(grep -Fc "$IP_HTTPS_ADDRESS/sample/" <<< "$links") == 10 ]]
grep -Fxq "QR=$IP_HTTPS_ADDRESS/sample/v2rayng" <<< "$links"
grep -Fxq "$IP_HTTPS_ADDRESS/sample/auto2" <<< "$(subscription_pair auto2)"
check_link
# Separate subscription host leaves the node hostname and directory untouched.
systemctl() { [[ "$*" == 'is-active --quiet sb-cf-sub.service' && "$active" == yes ]]; }
printf "%s\n" "server_name sub.example.org;" "sub_filter '$DIRECT_ADDRESS/' 'https://sub.example.org/';" > "$config"
active=no
if fixed_download_address "$config"; then exit 1; fi
active=yes
if DIRECT_ADDRESS=http://192.0.2.1:9090 fixed_download_address "$config"; then exit 1; fi
FIXED_DOWNLOAD=$(fixed_download_address "$config")
[[ "$FIXED_DOWNLOAD" == https://sub.example.org ]]
links=$(client_subscriptions)
grep -Fxq "$CF_ADDRESS/sample/qr" <<< "$links"
grep -Fxq "QR=$FIXED_DOWNLOAD/sample/v2rayng" <<< "$links"
grep -Fxq "$FIXED_DOWNLOAD/sample/clash-cf" <<< "$links"
grep -Fxq "$FIXED_DOWNLOAD/sample/auto" <<< "$(subscription_pair auto)"
[[ $(grep -Fc "$FIXED_DOWNLOAD/sample/" <<< "$links") == 10 ]]
FIXED_DOWNLOAD=''
SUB_TPL_SRC="$WORK_DIR/src"
mkdir "$SUB_TPL_SRC"
printf 'url: PROXY_PROVIDERS_URL\ntype: url-test\n' > "$SUB_TPL_SRC/clash"
write_provider_files "$CF_ADDRESS" -cf
grep -Fxq "url: $CF_ADDRESS/sample/proxies" "$WORK_DIR/clash-cf"
grep -Fxq "url: $CF_ADDRESS/sample/proxies-concord" "$WORK_DIR/concord-cf"
grep -Fxq "type: smart" "$WORK_DIR/concord-cf"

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
CF_ADDRESS="https://$ARGO_DOMAIN"
SUBSCRIBE_ADDRESS="$CF_ADDRESS"
grep -Fxq "$IP_HTTPS_ADDRESS/sample/clash-ip" <<< "$(subscription_pair clash)"
IP_HTTPS_ADDRESS=''
grep -Fxq "$DIRECT_ADDRESS/sample/clash-ip" <<< "$(subscription_pair clash)"
grep -Fxq "$CF_ADDRESS/sample/concord" <<< "$(subscription_pair concord)"
check_link
[[ "$(v2rayng_subscription)" != *229* ]]
write_v2rayng_subscription 'v2rayn://custom/abc'
[[ ! -s "$WORK_DIR/v2rayng" ]]
rm "$WORK_DIR/qrencode"
[[ "$(v2rayng_subscription)" == *"https://$ARGO_DOMAIN/sample/v2rayn" ]]
IS_ARGO=no_argo
ARGO_DOMAIN=stale.trycloudflare.com
CF_ADDRESS=''
SUBSCRIBE_ADDRESS="$DIRECT_ADDRESS"
result=$(v2rayng_subscription)
[[ "$result" == *230* && "$result" != *https://* && "$result" == *"$DIRECT_ADDRESS/sample/v2rayn"* ]]
echo 'v2rayNG subscription checks passed'
