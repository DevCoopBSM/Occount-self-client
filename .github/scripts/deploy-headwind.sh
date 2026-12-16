#!/usr/bin/env bash
set -euo pipefail

: "${MDM_URL:?Set KIOSK_MDM_URL}"
: "${MDM_APP_ID:?Set KIOSK_MDM_APP_ID}"
: "${MDM_CONFIG_ID:?Set KIOSK_MDM_CONFIG_ID}"
: "${MDM_LOGIN:?Set KIOSK_MDM_LOGIN}"
: "${MDM_PASSWORD:?Set KIOSK_MDM_PASSWORD}"
: "${APK_VERSION:?Set APK_VERSION from the release build}"
[[ "$MDM_APP_ID" =~ ^[1-9][0-9]*$ && "$MDM_CONFIG_ID" =~ ^[1-9][0-9]*$ ]]
case "${MDM_URL%/}" in
  http://127.0.0.1:8080) transport=(--proto '=http' --noproxy '*') ;;
  https://*) transport=(--proto '=https') ;;
  *) echo 'KIOSK_MDM_URL must use HTTPS or be http://127.0.0.1:8080.' >&2; exit 1 ;;
esac
[[ "$APK_VERSION" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([1-9][0-9]*)$ ]]
version=${BASH_REMATCH[1]}
code=${BASH_REMATCH[2]}
package=com.example.occount_self
apk=$1
umask 077
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
session=$tmp/cookies
touch "$session"
request() {
  local route=$1 reply
  shift
  reply=$(curl -q "${transport[@]}" --silent --show-error --fail --connect-timeout 10 --max-time 180 \
    -H 'Accept: application/json' \
    --cookie "$session" --cookie-jar "$session" "$@" "${MDM_URL%/}/rest/$route") || return
  if ! jq -e '.status == "OK"' >/dev/null <<< "$reply"; then
    printf 'Headwind rejected %s\n' "$route" >&2
    return 1
  fi
  jq -c '.data' <<< "$reply"
}
post_json() {
  local route=$1 method=$2
  request "$route" -X "$method" -H 'Content-Type: application/json' --data-binary @-
}

options=$(request public/auth/options)
public_key=$(jq -r '.publicKey // empty' <<< "$options")
if [[ -n "$public_key" ]]; then
  printf '%s' "$public_key" | openssl base64 -d -A > "$tmp/key.der"
  password=$(printf '%s' "$MDM_PASSWORD" | openssl pkeyutl -encrypt -pubin -keyform DER \
    -inkey "$tmp/key.der" -pkeyopt rsa_padding_mode:pkcs1 | openssl base64 -A)
else
  password=$(printf '%s' "$MDM_PASSWORD" | openssl dgst -md5 -binary | xxd -p | tr '[:lower:]' '[:upper:]')
fi
export MDM_ENCODED_PASSWORD="$password"
login=$(jq -n '{login:env.MDM_LOGIN,password:env.MDM_ENCODED_PASSWORD}' | post_json public/auth/login POST)
unset MDM_ENCODED_PASSWORD MDM_PASSWORD password
jq -e 'type == "object" and .twoFactor != true' >/dev/null <<< "$login"
app=$(request "private/applications/$MDM_APP_ID")
jq -e --arg package "$package" '.pkg == $package and .system == false and .runAfterInstall == true' >/dev/null <<< "$app" || {
  echo 'Expected a non-system Occount Kiosk application with Run after installation enabled.' >&2
  exit 1
}
configs=$(request private/configurations/list)
jq -e --argjson cid "$MDM_CONFIG_ID" 'any(.[]; .id == $cid and .name == "Managed Launcher")' >/dev/null <<< "$configs" || {
  echo 'Configured ID does not match an accessible Managed Launcher configuration.' >&2
  exit 1
}
versions=$(request "private/applications/$MDM_APP_ID/versions")

verify_assignment() {
  request "private/applications/version/$1/configurations" |
    jq -e --argjson cid "$MDM_CONFIG_ID" 'any(.[]; .configurationId == $cid and .action == 1 and .remove != true)' >/dev/null
}

if [[ "$apk" == --check-assignment ]]; then
  if ! vid=$(jq -er --arg version "$version" --argjson code "$code" '
    [.[] | select(.version == $version and ((.versionCode // 0) | tonumber) == $code) | .id] |
    select(length == 1) | .[0] | select(type == "number" and . > 0)' <<< "$versions") || ! verify_assignment "$vid"; then
    echo "Headwind has not confirmed $APK_VERSION as assigned to Managed Launcher; refusing to patch." >&2
    exit 1
  fi
  printf 'Headwind confirmed %s is assigned to Managed Launcher.\n' "$APK_VERSION"
  exit 0
fi
jq -e --arg version "$version" --argjson code "$code" \
  'all(.[]; ((.versionCode // 0) | tonumber) < $code and .version != $version)' >/dev/null <<< "$versions" || {
  echo 'Headwind already has this or a newer build. Inspect Versions before retrying.' >&2
  exit 1
}
upload=$(request private/web-ui-files -F "file=@$apk;filename=occount-kiosk-$version-$code.apk")
created=$(jq -ce --arg package "$package" --arg version "$version" --argjson code "$code" --argjson id "$MDM_APP_ID" '
  select(.fileDetails.pkg == $package and .fileDetails.version == $version and
         (.fileDetails.versionCode | tonumber) == $code and (.serverPath | type == "string" and length > 0)) |
  {applicationId:$id, filePath:.serverPath, pkg:$package, version:$version, versionCode:$code,
   arch:.fileDetails.arch, autoUpdate:false}' <<< "$upload" | post_json private/applications/versions PUT)
vid=$(jq -er '.id | select(type == "number" and . > 0)' <<< "$created")
links=$(request "private/applications/version/$vid/configurations")
# The API replaces the whole version assignment list, so preserve other active links.
jq -ce --argjson vid "$vid" --argjson cid "$MDM_CONFIG_ID" '
  select([.[] | select(.configurationId == $cid and .configurationName == "Managed Launcher")] | length == 1) |
  {applicationVersionId:$vid, configurations:[.[] |
   if .configurationId == $cid then .action = 1 | .remove = false | .notify = true
   elif .action != 0 then .notify = false else empty end]}' <<< "$links" |
  post_json private/applications/version/configurations POST >/dev/null
verify_assignment "$vid"
printf 'Headwind assigned Occount Kiosk %s+%s to Managed Launcher. Device installation is not verified.\n' "$version" "$code"
