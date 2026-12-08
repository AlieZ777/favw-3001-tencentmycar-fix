#!/bin/sh
set -eu
umask 022

stock=/lge/app_ro/navi/naviengine/package/vw/cn
selector=/data/lge/navi/navicore
trial=/run/favw-3001-faw-popup-r1
stock_hash=51225cb0b8400c066df28cccd219df72ffae63d777d5fd12787cd2835acdc72b
repair_hash=5ca5566dc3eb0231aa8c97970534ebcf515506fe6a0427ff4b43a7bf66b9ecfc

verify_hash() {
    result=$(sha256sum "$1") || return 1
    if [ "${result%% *}" != "$2" ]; then
        printf 'SHA-256 不匹配，停止准备 %s\n' "$1" >&2
        return 1
    fi
}

[ "$(readlink "$selector")" = "$stock" ]
verify_hash "$stock/MXNavi/MXNavi" "$stock_hash"
verify_hash "$stock/MXNavi/libMXProtocol.so" d9865f804b664d6408b458c9ec935925b0ad993da2beb6f5602f12c7fa87f673
verify_hash "$stock/MXNavi/libSDKBusinessIF.so" bbf26f38735bf4bbeb5e4dbfb57bb651833394e3aa376fdca2d59c42a6ff9b73
cmp -s "$stock/navi_version" /navi_data/navi_version
mkdir -m 0755 "$trial"
mkdir -m 0755 "$trial/MXNavi"

for entry in "$stock"/* "$stock"/.[!.]* "$stock"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    name=${entry##*/}
    [ "$name" != MXNavi ] || continue
    ln -s "$entry" "$trial/$name"
done
for entry in "$stock/MXNavi"/* "$stock/MXNavi"/.[!.]* "$stock/MXNavi"/..?*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    name=${entry##*/}
    [ "$name" != MXNavi ] || continue
    ln -s "$entry" "$trial/MXNavi/$name"
done

upload="$trial/MXNavi/repair.upload"
trap 'rm -f "$upload"' EXIT
cat > "$upload"
verify_hash "$upload" "$repair_hash"
chmod 0755 "$upload"
/lib/ld-linux-aarch64.so.1 --verify "$upload"
mv -T "$upload" "$trial/MXNavi/MXNavi"
[ "$(readlink "$selector")" = "$stock" ]
printf '%s\n' NAV_REPAIR_STAGED_AND_VERIFIED
