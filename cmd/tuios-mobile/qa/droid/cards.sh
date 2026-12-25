#!/usr/bin/env bash
# cards.sh: takes a picture of each demo card in the shade (light, dark, largest
# text), over the home screen, and on the lock screen.
set -uo pipefail
out=${TUIOS_SHOTS:?}
mkdir -p "$out"
app=dev.tuios.mobile
adb install -r -g "$TUIOS_APK"
adb logcat -G 16M
adb logcat -c
adb logcat -v time >"$out/logcat.txt" &
adb shell am start -W -n $app/dev.mygo.MyGoActivity
all="task-work list-work tilly-work task-asks list-asks tilly-asks task-done list-done tilly-done task-lost list-seven task-seven who-asks"
count() { grep -c "CARD $1 " "$out/logcat.txt" || true; }
next() {
	local was end=$((SECONDS + 150))
	was=$(count "$1")
	until [ "$(count "$1")" -gt "$was" ]; do
		[ $SECONDS -gt $end ] && { echo "no card $1" | tee -a "$out/report.md"; return 1; }
		sleep 0.3
	done
	sleep 2
}
shot() { adb exec-out screencap -p >"$out/$1.png"; }
round() {
	local c
	for c in $all; do
		next "$c" || continue
		shot "$1-$c"
	done
}
next task-work
adb shell input keyevent KEYCODE_HOME
adb shell cmd statusbar expand-notifications
sleep 2
for look in light dark; do
	[ $look = dark ] && adb shell cmd uimode night yes || adb shell cmd uimode night no
	sleep 2
	adb shell cmd statusbar expand-notifications
	round "shade-$look"
done
adb shell settings put system font_scale 2.0
sleep 3
adb shell cmd statusbar expand-notifications
round shade-large
adb shell settings put system font_scale 1.0
sleep 3
adb shell cmd statusbar expand-notifications
if next task-asks; then
	adb shell uiautomator dump /sdcard/ui.xml >/dev/null
	adb shell cat /sdcard/ui.xml >"$out/asks.xml"
	at=$(grep -oE 'text="Reject"[^>]*bounds="\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]"' "$out/asks.xml" | grep -oE '[0-9]+,[0-9]+' | tr ',\n' '  ')
	set -- $at
	if [ $# -ge 4 ]; then
		adb shell input tap $((($1 + $3) / 2)) $((($2 + $4) / 2))
		sleep 2
	fi
	echo "press on Reject: $(grep -m1 'live card: deny' "$out/logcat.txt" || echo 'nothing reached Go')" | tee -a "$out/report.md"
fi
adb shell cmd statusbar collapse
adb shell input keyevent KEYCODE_HOME
round home
adb shell dumpsys notification --noredact >"$out/notifications.txt"
adb shell locksettings set-disabled false
adb shell locksettings set-pin 1111
adb shell svc power stayon false
adb shell input keyevent KEYCODE_SLEEP
sleep 3
adb shell input keyevent KEYCODE_WAKEUP
for c in task-work task-asks who-asks; do
	next "$c" || continue
	adb shell input keyevent KEYCODE_WAKEUP
	sleep 1
	shot "lock-$c"
done
grep -E "FATAL EXCEPTION|CARD .*(not allowed|error)" "$out/logcat.txt" | head | tee -a "$out/report.md"
grep -oE "PROMOTED_ONGOING" "$out/notifications.txt" | sort | uniq -c | tee -a "$out/report.md"
ls "$out" | wc -l
