#!/bin/sh
set -eu
umask 022

stock=/lge/app_ro/navi/naviengine/package/vw/cn
selector=/data/lge/navi/navicore
trial=/run/favw-3001-faw-popup-r1
repair_hash=5ca5566dc3eb0231aa8c97970534ebcf515506fe6a0427ff4b43a7bf66b9ecfc
timer=favw-3001-faw-popup-restore
restore="$trial/restore-stock.sh"

[ "$(readlink "$selector")" = "$stock" ]
set -- $(sha256sum "$trial/MXNavi/MXNavi")
[ "$1" = "$repair_hash" ]
cmp -s "$trial/navi_version" /navi_data/navi_version
systemctl is-active --quiet naviengine.service
old_pid=$(systemctl show naviengine.service -p MainPID --value)
[ "$old_pid" -gt 0 ]

cat > "$restore" <<'EOF'
#!/bin/sh
set -eu
stock=/lge/app_ro/navi/naviengine/package/vw/cn
selector=/data/lge/navi/navicore
trial=/run/favw-3001-faw-popup-r1
[ "$(readlink "$selector" || true)" = "$trial" ] || exit 0
tmp=/data/lge/navi/.favw-navicore-restore.$$
trap 'rm -f "$tmp"' EXIT
ln -s "$stock" "$tmp"
mv -Tf "$tmp" "$selector"
[ "$(readlink "$selector")" = "$stock" ]
systemctl --no-block restart naviengine.service
printf '%s\n' NAV_STOCK_RESTORED
EOF
chmod 0700 "$restore"
systemd-run --quiet --unit="$timer" --on-active=300s /bin/sh "$restore"
systemctl is-active --quiet "$timer.timer"

tmp=/data/lge/navi/.favw-navicore-trial.$$
trap 'rm -f "$tmp"' EXIT
ln -s "$trial" "$tmp"
mv -Tf "$tmp" "$selector"
[ "$(readlink "$selector")" = "$trial" ]
if ! systemctl --no-block restart naviengine.service; then
    /bin/sh "$restore"
    exit 2
fi

count=0
while [ "$count" -lt 35 ]; do
    pid=$(systemctl show naviengine.service -p MainPID --value)
    if [ "$pid" -gt 0 ] && [ "$pid" != "$old_pid" ] &&
        [ "$(readlink "/proc/$pid/exe" || true)" = "$trial/MXNavi/MXNavi" ] &&
        systemctl is-active --quiet naviengine.service vw-hmi.service; then
        sleep 3
        if [ "$(systemctl show naviengine.service -p MainPID --value)" = "$pid" ] &&
            [ "$(readlink "/proc/$pid/exe" || true)" = "$trial/MXNavi/MXNavi" ] &&
            systemctl is-active --quiet naviengine.service &&
            systemctl is-active --quiet vw-hmi.service; then
            printf '%s\n' NAV_REPAIR_TRIAL_RUNNING
            exit 0
        fi
    fi
    sleep 1
    count=$((count + 1))
done
/bin/sh "$restore"
exit 3
