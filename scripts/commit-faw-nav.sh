#!/bin/sh
set -eu
umask 022

stock=/lge/app_ro/navi/naviengine/package/vw/cn
selector=/data/lge/navi/navicore
trial=/run/favw-3001-faw-popup-r1
deployed=/data/lge/navi/favw-3001-faw-popup-r1
repair_hash=5ca5566dc3eb0231aa8c97970534ebcf515506fe6a0427ff4b43a7bf66b9ecfc
trial_timer=favw-3001-faw-popup-restore
commit_timer=favw-3001-faw-popup-commit-restore
restore="$trial/restore-committed.sh"

[ "$(readlink "$selector")" = "$trial" ]
previous_pid=$(systemctl show naviengine.service -p MainPID --value)
[ "$previous_pid" -gt 0 ]
[ "$(readlink "/proc/$previous_pid/exe")" = "$trial/MXNavi/MXNavi" ]
set -- $(sha256sum "$trial/MXNavi/MXNavi")
[ "$1" = "$repair_hash" ]
cmp -s "$trial/navi_version" /navi_data/navi_version

mkdir -m 0755 "$deployed"
mkdir -m 0755 "$deployed/payload"
cp -a "$trial/MXNavi" "$deployed/MXNavi"
mv -T "$deployed/MXNavi/MXNavi" "$deployed/payload/MXNavi"
ln -s "$stock/navi_version" "$deployed/navi_version"
ln -s "$stock/MXNaviData" "$deployed/MXNaviData"
set -- $(sha256sum "$deployed/payload/MXNavi")
[ "$1" = "$repair_hash" ]

cat > "$deployed/MXNavi/MXNavi" <<'EOF'
#!/bin/sh
stock=/lge/app_ro/navi/naviengine/package/vw/cn/MXNavi
repair=/data/lge/navi/favw-3001-faw-popup-r1/payload/MXNavi
matches() {
    result=$(sha256sum "$1") || return 1
    [ "${result%% *}" = "$2" ]
}
if matches "$stock/MXNavi" 51225cb0b8400c066df28cccd219df72ffae63d777d5fd12787cd2835acdc72b &&
    matches "$stock/libMXProtocol.so" d9865f804b664d6408b458c9ec935925b0ad993da2beb6f5602f12c7fa87f673 &&
    matches "$stock/libSDKBusinessIF.so" bbf26f38735bf4bbeb5e4dbfb57bb651833394e3aa376fdca2d59c42a6ff9b73 &&
    matches "$repair" 5ca5566dc3eb0231aa8c97970534ebcf515506fe6a0427ff4b43a7bf66b9ecfc; then
    exec "$repair" "$@"
fi
exec "$stock/MXNavi" "$@"
EOF
chmod 0755 "$deployed/MXNavi/MXNavi"
/bin/sh -n "$deployed/MXNavi/MXNavi"

cat > "$restore" <<'EOF'
#!/bin/sh
set -eu
stock=/lge/app_ro/navi/naviengine/package/vw/cn
selector=/data/lge/navi/navicore
deployed=/data/lge/navi/favw-3001-faw-popup-r1
[ "$(readlink "$selector" || true)" = "$deployed" ] || exit 0
tmp=/data/lge/navi/.favw-navicore-restore-commit.$$
trap 'rm -f "$tmp"' EXIT
ln -s "$stock" "$tmp"
mv -Tf "$tmp" "$selector"
systemctl --no-block restart naviengine.service
echo NAV_STOCK_RESTORED
EOF
chmod 0700 "$restore"
systemctl is-active --quiet "$trial_timer.timer"
systemd-run --quiet --unit="$commit_timer" --on-active=95s /bin/sh "$restore"
systemctl is-active --quiet "$commit_timer.timer"
systemctl stop "$trial_timer.timer"
[ "$(readlink "$selector")" = "$trial" ]

tmp=/data/lge/navi/.favw-navicore-deploy.$$
trap 'rm -f "$tmp"' EXIT
ln -s "$deployed" "$tmp"
mv -Tf "$tmp" "$selector"
sync
if ! systemctl --no-block restart naviengine.service; then
    /bin/sh "$restore"
    exit 2
fi

attempt=0
while [ "$attempt" -lt 38 ]; do
    pid=$(systemctl show naviengine.service -p MainPID --value)
    if [ "$pid" -gt 0 ] && [ "$pid" != "$previous_pid" ] &&
        [ "$(readlink "/proc/$pid/exe" || true)" = "$deployed/payload/MXNavi" ] &&
        systemctl is-active --quiet naviengine.service &&
        systemctl is-active --quiet vw-hmi.service; then
        sleep 4
        if [ "$(systemctl show naviengine.service -p MainPID --value)" = "$pid" ] &&
            [ "$(readlink "/proc/$pid/exe" || true)" = "$deployed/payload/MXNavi" ] &&
            [ "$(readlink "$selector")" = "$deployed" ] &&
            systemctl is-active --quiet naviengine.service &&
            systemctl is-active --quiet vw-hmi.service; then
            set -- $(sha256sum "/proc/$pid/exe")
            [ "$1" = "$repair_hash" ]
            systemctl stop "$commit_timer.timer"
            echo NAV_REPAIR_PERSISTENT_AND_RUNNING
            exit 0
        fi
    fi
    sleep 1
    attempt=$((attempt + 1))
done
/bin/sh "$restore"
exit 3
