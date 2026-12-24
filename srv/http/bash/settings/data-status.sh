#!/bin/bash

. /srv/http/bash/common.sh

statusCmd() {
	status=$( eval "$1" | grep . )
	echo "\
<bll># $1</bll>
$status"
}

case $1 in

albumignore )
	echo "\
<bll># /srv/http/data/mpd/albumignore</bll>
$( cat $dirmpd/albumignore )
"
	;;
audio )
	status="\
<bll># aplay -l | grep -E 'bcm2835|vc4-hdmi'</bll>
$( aplay -l 2> /dev/null | grep -E 'bcm2835|vc4-hdmi' || echo '(No audio devices)' )
"
	hdmi=$( ls /sys/class/drm/card*-HDMI-A-*/status )
	if (( $( wc -l <<< $hdmi ) == 1 )); then
		status+="
<bll># cat $hdmi</bll>
HDMI: $( cat $hdmi )"
	else
		status+="
<bll># cat /sys/class/drm/card*-HDMI-A-*/status</bll>"
		for file in $hdmi; do
			status+="
HDMI ${file: -8:1}: $( cat $file )"
		done
	fi
	echo "$status"
	;;
bluetooth )
	statusCmd 'rfkill list bluetooth'
	echo
	statusCmd 'bluetoothctl show'
	;;
btmixer )
	statusCmd 'amixer -MD bluealsa'
	;;
device )
	. $dirshm/output
	if statePlay; then
		cmd="cat /proc/asound/card$card/pcm*p/sub*/hw_params"
		echo "\
<bll># $cmd</bll> <gr>(playing)</gr>
$( $cmd )"
	else
		if [[ $name == "On-board HDMI"* ]]; then
			cat /sys/class/drm/card$card-HDMI-A-$(( card + 1 ))/status | grep -q ^disconnected && DISCONNECTED=1
		fi
		if [[ $DISCONNECTED ]]; then
			echo '(HDMI not connected)'
		else
			cmd="aplay -D hw:$card /dev/zero --dump-hw-params"
			echo "\
<bll># $cmd</bll> <gr>(stopped)</gr>
$( timeout 0.1 $cmd 2>&1 | sed -n '1,/^TICK/ p' )"
		fi
	fi
	;;
infobluetooth )
	dbuspath=$( bluealsactl list-pcms | grep ${2//:/_} )
	if [[ $dbuspath ]]; then
		statusCmd "bluealsactl info $dbuspath"
		echo
	fi
	statusCmd "bluetoothctl info $2"
	;;
infocamilla | configuration )
	[[ $2 ]] && CONFIG="$dircamilladsp/configs/$2" || CONFIG=$( getVar CONFIG /etc/default/camilladsp )
	statusCmd "cat \"$CONFIG\""
	;;
infostorage )
	DEV=$2
	if [[ ${DEV:0:8} == /dev/mmc ]]; then
		dev=/sys/block/${DEV:5:-2}/device
		cmd="for c in cid csd scr; do mmc \$c read $dev; done"
	else
		dev=$( tr -d 0-9 <<< $DEV )
		cmd="lsblk -no vendor,model $dev"
		param=$( hdparm -I $DEV )
		if [[ $param ]]; then
			data="
<bll># hdparm -I $DEV</bll>
$( sed -E -e '1,3 d' -e '/^ATA device|Media.*:|Serial.*:|Transport:/ d' <<< $param )"
		fi
	fi
	status="\
<bll># $cmd</bll>
$( eval $cmd | awk NF )"
	[[ $data ]] && status+="
$data"
	echo "$status"
	;;
infowlan )
	if [[ $2 ]]; then
		wlandev=$( netDevice w )
		if ip addr show $wlandev | grep -q 'state DOWN'; then
			DOWN=1
			ip link set $wlandev up
		fi
		cmd="iw dev $wlandev scan ssid \"$2\""
		data=$( eval $cmd )
		[[ ! $data ]] && data='(Not found)'
		echo "\
<bll># $cmd</bll>
$data"
		[[ $DOWN ]] && ip link set $wlandev down
	else
		$dirsettings/data-service.sh ap nostatus
	fi
	;;
lan )
	lan=$( netDevice e )
	statusCmd "ip -s link show dev $lan"
	;;
mixer )
	cmd='amixer scontents'
	devices="\
<bll># $cmd</bll>"
	card=$( getVar card $dirshm/output )
	aplayname=$( aplay -l | awk -F'[][]' '/^card $card/ {print $2}' )
	if [[ $aplayname != RPi-Cirrus ]]; then
		mixers=$( $cmd )
		[[ ! $mixers ]] && mixers="<gr>(card $card: no mixers)</gr>"
		devices+="
$mixers"
	else
		devices+="
(custom controls)"
	fi
	echo "$devices"
	;;
mpdignore )
	files=$( < $dirmpd/mpdignorelist )
	list="\
<bll># find /mnt/MPD -name .mpdignore</bll>"
	while read file; do
		lines=$( < "$file" )
		[[ $file == /mnt/MPD/NAS/.mpdignore ]] && lines=$( sed 's|^data$|& <yl>(rAudio Shared Data)</yl>|' <<< $lines )
		list+="
$file
$( sed "s|^|  <g>../</g>|" <<< $lines )"
	done <<< $files
	echo "$list"
	;;
nonutf8 )
	cat $dirmpd/nonutf8
	;;
output )
	statusCmd 'aplay -l | grep ^card'
	[[ -e $dirshm/sink ]] && echo && statusCmd 'bluealsa-aplay -L'
	echo
	statusCmd 'cat /etc/asound.conf'
	;;
status )
	filebootlog=/tmp/bootlog
	[[ -e $filebootlog ]] && cat $filebootlog && exit
# --------------------------------------------------------------------
	cmd='systemd-analyze | head -n 1'
	startupfinished=$( eval $cmd )
	if grep -q 'Startup finished' <<< $startupfinished; then
		cmd1='journalctl -b'
		echo "\
<bll># $cmd</bll>
$startupfinished

<bll># $cmd1</bll>
$( eval $cmd1 | sed -n '1,/Startup finished.*kernel/ p' )" | tee $filebootlog
	else
		eval $cmd1
	fi
	;;
storage )
	statusCmd 'cat /etc/fstab'
	[[ ! -e $dirusb ]] && nas=/NAS
	cmd="mount | grep /mnt/MPD$nas/USB"
	mntusb=$( eval "$cmd" )
	[[ $mntusb ]] && echo "
<bll># $cmd</bll>
$mntusb"
	;;
system )
	statusCmd 'cat /boot/cmdline.txt'
	data="
<bll># cat /boot/config.txt</bll>
$( grep -Ev '^#|^\s*$' /boot/config.txt )"
	cmd="grep '^IgnorePkg *= *[a-z]' /etc/pacman.conf"
	ignorepkg=$( eval $cmd )
	[[ $ignorepkg ]] && data+="

<bll># $cmd</bll>
$ignorepkg"
	echo "$data"
	;;
timezone )
	statusCmd timedatectl
	echo "
<bll># cat /etc/systemd/timesyncd.conf</bll>
$( grep -v ^# /etc/systemd/timesyncd.conf | awk NF )

<bll># cat /etc/pacman.d/mirrorlist</bll>
$( grep -Ev '^#|^$' /etc/pacman.d/mirrorlist )"
	;;
wl )
	statusCmd 'iw dev'
	echo
	statusCmd "iw dev $( netDevice w ) link"
	;;
wlan )
	statusCmd 'rfkill list wlan'
	echo
	statusCmd 'iw reg get'
	echo
	statusCmd 'iw list'
	;;
* )
	$dirsettings/data-service.sh $1
	;;

esac
