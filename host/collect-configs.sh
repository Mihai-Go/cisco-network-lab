#!/bin/bash
# Save each router's running configuration with credentials, the self-signed
# certificate and the virtual serial number removed. Prompts for the router
# password once per router.
# Usage: ./host/collect-configs.sh ./configs
OUT="${1:-./configs}"
mkdir -p "$OUT"
for p in "11 hq-r1" "12 br-r1" "13 isp1-r" "14 isp2-r"; do set -- $p
  ssh labadmin@192.168.122.$1 "show running-config" \
  | sed -E '/^Building configuration/d; /^Current configuration/d; /^! Last configuration change/d; /^! NVRAM config last updated/d; s/^(username .* secret) .*/\1 <REDACTED>/; s/^(license udi pid [^ ]+ sn ).*/\1<SERIAL>/; /^crypto pki /,/^!/d' \
  | sed '/./,$!d' \
  > "$OUT/$2.cfg"
done
grep -n -i -E "secret|password|certificate|crypto pki|license udi" "$OUT"/*.cfg
