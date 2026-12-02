#!/bin/bash

. /srv/http/bash/common.sh

if pgrep mkfs &> /dev/null; then
	[[ -e $dirshm/formatting ]] && name=$( < $dirshm/formatting ) || name='Local Storage'
	echo "Currently formatting <wh>$name</wh>"
	exit
# --------------------------------------------------------------------
fi

args2var "$1"

playerStop

if [[ -e $filesharedip ]]; then
	if nfsServerActive; then # server rAudio
		if [[ $( ipSharedData ) ]]; then
			[[ ! $CONFIRM ]] && echo nfs && exit
# --------------------------------------------------------------------
			pushNfsServer false
		fi
	fi
	ipaddress=$( ipAddress )
	sed -i "/$ipaddress/ d" $filesharedip
fi
[[ -e $dirsystem/camilladsp ]] && $dirsettings/camilla.sh saveconfig
if [[ -s $dirshm/Connected ]]; then
	while read mac; do
		[[ $( bluetoothSinkSource $mac ) != source ]] && connected+=$mac$'\n'
	done < <( cut -d' ' -f2 $dirshm/Connected )
	[[ $connected ]] && echo "$connected" > $dirsystem/btconnected
fi
[[ $CMD == reboot || $1 == reboot ]] && REBOOT=1
[[ -e $dirshm/relayson ]] && $dirbash/relays.sh off
[[ -e $dirshm/audiocd ]] && audioCDplClear
playerActive upnp && mpc -q clear
if [[ $REBOOT ]]; then
	delay=$( systemd-analyze | awk '/^Startup/ {s=$NF; sub(/s$/,"",s); printf "%d\n", s + 8}' )
else
	case $( tr '\0' ' ' < /proc/device-tree/compatible ) in
		*bcm271[12]* ) delay=10;;
		*bcm2837*    ) delay=12;;
		*            ) delay=16;;
	esac
fi
pushData power '{ "type": "'$CMD'", "delay": '$(( delay * 1000 ))' }'
if mount | grep -q -m1 $dirnas; then
	umount -l $dirnas/* &> /dev/null
	sleep 3
fi
dir=/sys/class/backlight/rpi_backlight
if [[ -d $dir ]]; then
	sudo echo 1 > $dir/bl_power
elif [[ -e $dirsystem/localbrowser ]]; then
	xExportEnv off
fi
logoLcdOled
rm -rf /var/lib/alsa
mv $dirshm/alsa /var/lib
[[ -e /boot/shutdown.sh ]] && /boot/shutdown.sh
[[ $REBOOT ]] && reboot || poweroff
