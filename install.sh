#!/bin/bash

alias=r1

. /srv/http/bash/settings/addons.sh

# 20270111
file=$dirsystem/lcdchar.json
if ! grep -q ROWS $file; then
	rows='"ROWS": '
	[[ $( jq .COLS $file ) == 20 ]] && rows+=4 || rows+=2
	sed -i "/CHARMAP/ i\  $rows," $file
fi

# 20261231
if grep -q dtparam=i2s=on /boot/config.txt && [[ ! -e $dirsystem/i2smodule ]]; then
	mv $dirsystem/audio{-output,_device}
	cp $dirsystem/{audio_device,i2smodule}
	rm -f $dirsystem/audio-* /etc/pacman.d/hooks/90-systemd-update.hook
fi

if [[ -e /boot/kernel.img && $( pacman -Q linux-rpi-legacy ) != *6.18.70-1 ]]; then
	packages+=' linux-rpi-legacy'
	sed -i '/^hdmi_drive=2/ d' /boot/config.txt
fi

dir=/etc/udev/rules.d
if [[ -e $dir/cdrom.rules ]]; then
	rm -f $dir/*
	files=80-ntfs,99-cdrom,99-usbstorage,bluetooth,hdmi,mouse,usbbluetooth,usbdac,usbwifi
	curl -sLO --output-dir $dir "https://github.com/rern/rOS/raw/refs/heads/main$dir/{$files}.rules"
	udevadm control --reload-rules
	udevadm trigger
	for file in /etc/conf.d/devmon /etc/udevil/udevil.conf; do
		curl -sLo $file https://github.com/rern/rOS/raw/refs/heads/main$file
	done
	restart+=' devmon@http'
fi

if [[ -e /bin/firefox && ! -e /bin/xdotool ]]; then
	packages+=' xdotool'
	if systemctl -q is-active localbrowser; then
		LOCALBROWSER=1
		localBrowserOff
	fi
	rm -rf /root/{.cache,.config}/mozilla/firefox
fi

# 20261212
[[ -e $dirsystem/mpdoled ]] && mv $dirsystem/mpd{,_}oled

restart+=' bluetooth-button rotaryencoder'

if [[ ! -e /bin/bluealsad ]]; then
	packages+=' bluealsa'
	restart+=' bluealsa'
	rm -rf /etc/systemd/system/bluealsa.service.d
fi

if [[ ! -e /bin/lcdchar ]]; then
	packages+=' lcdchar'
	restart+=' lcdchar'
	rm -rf /etc/systemd/system/lcdchar.service
fi

if [[ $( mpd_oled -v ) != 'mpd_oled 0.05' ]]; then
	packages+=' mpd_oled'
	restart+=' mpd_oled'
fi

# 20261101
if [[ ! -e $dirshm/alsa ]]; then
	mv /var/lib/alsa $dirshm/alsa
	ln -s $dirshm/alsa /var/lib
fi

! grep -q volume.value $dirbash/mpdidle.sh && restart+=' mpd'


[[ ! -e $dirsystem/btdisable ]] && touch $dirsystem/bluetooth

file=/etc/systemd/system/bluetoothbutton.service
if [[ -e $file ]]; then
	sed -i 's/bluetoothbutton/bluetooth-button/' $file
	mv $file ${file/bluetoothbutton/bluetooth-button}
fi

file=/etc/systemd/system/bluealsa-dbus.service
if [[ -e $file ]]; then
	sed -i 's/bluealsa/bluez/' $file
	mv $file ${file/bluealsa/bluez}
fi

file=/etc/systemd/system/bluez-volume.service
[[ ! -e $file ]] && echo "\
[Unit]
Description=BlueZ volume monitor

[Service]
ExecStart=/srv/http/bash/bluez-volume.sh" > $file

file=/etc/bluetooth/main.conf
sed -i 's/#*\(AlwaysPairable *=\).*/\1 true/' $file

file=/etc/systemd/system/bluetooth.service.d/override.conf
if grep -q bluealsa-aplay $file; then
	sed -i 's/ bluealsa-aplay.*//' $file
	restart+=' bluetooth'
fi

if [[ -e /bin/camilladsp ]]; then
	systemctl -q is-active camilladsp && restart+=' camilladsp'
	systemctl stop camilladsp
	[[ $( pacman -Q camilladsp ) == 'camilladsp 4.1.3-1' ]] && packages+=' camilladsp'
	dir_bt=$dircamilladsp/configs-bt
	if systemctl -q is-active camilladsp; then # running with bluetooth
		file_current=$( getVar CONFIG /etc/default/camilladsp )
		if [[ $( dirname "$file_current" ) == $dir_bt ]]; then
			dbuspath=$( bluealsa-cli list-pcms | grep -E '(sink|sourcs)$' )
			mac=$( sed -E 's|.*/dev_([^/]*).*|\1|; s|_|:|g' <<< $dbuspath )
			sed -i "s|/configs-bt/|/configs/$mac/|" /etc/default/camilladsp
			dir_new=$dircamilladsp/configs/$mac
			if (( $( bluetoothctl devices | wc -l ) == 1 )); then
				mv $dir_bt $dir_new
			else
				mkdir -p $dir
				mv "$file_current" $dir_new
			fi
		fi
	fi
	if [[ $( ls $dir_bt 2> /dev/null ) ]]; then # not exactly which is sink / source
		devices=$( bluetoothctl devices | cut -d' ' -f2- )
		if (( $( wc -l <<< $devices ) > 1 )); then
			warning="
$warn CamillaDSP for Bluetooth:
- Configuration files need to be moved manually.
- Create and move files to each directory:

$( sed "s|^|$dircamilladsp/configs/|; s| [^ ]| ---&|" <<< $devices )
"
		else
			dir_new=$dircamilladsp/configs/$( cut -d' ' -f1 <<< $devices )
			mkdir -p $dir_new
			mv $dir_bt $dir_new
		fi
	fi
	
	file=/etc/default/camilladsp
	if ! grep -q ^STATE $file; then
		sed -i -e 's/FILE//
' -e '$ a\STATE=/srv/http/data/camilladsp/state.yml
' -e '/^GAIN\|^MUTE/ d
' $file
		sed -i 's/LOGFILE.*/LOG -s $STATE/' /lib/systemd/system/camilladsp.service
	fi
	for file in /etc/camilladsp/configs/camilladsp.yml $dircamilladsp/configs/camilladsp.yml; do
		! grep -q 'volume_ramp_time: 0.0' $file && sed -i -E 's/(volume_ramp_time:).*/\1 0.0/' $file
	done
fi

#-------------------------------------------------------------------------------
[[ $packages ]] && pacman -Sy --noconfirm $packages

installstart "$1"

hash=$( sed -n '/^.hash/ {s/[^0-9]//g; p}' /srv/http/function.php )
rm -rf /srv/http/assets/{css,js}

getinstallzip
arch=$( uname -m )
mv $dirbash/status{.$arch,}
rm $dirbash/status.*

. $dirbash/common.sh

sed -i -E "s/^(.hash.*v=).*/\1$( date +%s )';/" /srv/http/common.php # static cache bust - css, js
! grep -q -m1 "^\$hash.*$hash" /srv/http/function.php && imageCacheBust $hash
chmod -R +x $dirbash
if [[ ! -e /bin/camilladsp ]]; then
	rm -rf $dircamilladsp
	find /srv/http -type f -name camilla* -delete
fi
if [[ -e /bin/firefox ]]; then
	splashRotate
else
	rm -f $dirbash/startx.sh $dirsettings/features-localbrowser.sh
fi
[[ -e $dirsystem/color ]] && $dirbash/cmd.sh color
rm -f $dirshm/system

if [[ $restart ]]; then
	systemctl daemon-reload
	systemctl try-restart $( tr ' ' '\n' <<< $restart | sort -u )
fi

[[ -e /bin/vapoursynth ]] && pacman -Rdd --noconfirm vapoursynth # fix: armv7h terminal error on open

# 20261229
file=/boot/config.txt
sed -i '/hdmi_force_hotplug/ d' $file
if ! grep -q vc4-kms-v3d $file; then
	if grep -q dtparam=i2s=on $file; then
		onoff=OFF
	else
		grep -q dtparam=audio=on $file && onoff=ON || onoff=OFF
	fi
	$dirsettings/system.sh "audio
$onoff"
fi

if [[ $LOCALBROWSER ]] && ! grep -q ^tmpfs /etc/fstab; then
	fstab="\
$( < /etc/fstab )
tmpfs /root/.config/mozilla tmpfs defaults,noatime,mode=0700,size=64M 0 0
tmpfs /root/.cache/mozilla  tmpfs defaults,noatime,mode=0700,size=32M 0 0
"
	fstabColumnReload "$fstab"
	systemctl restart bootsplash localbrowser
fi

# 20260909
$dirbash/webradio-convert.sh

installfinish

# 20261101
$dirsettings/player-conf.sh
[[ $warning ]] && echo "$warning"
