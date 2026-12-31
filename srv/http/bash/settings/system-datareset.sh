#!/bin/bash

exec &> /dev/null # suppress stdout stderr

. /srv/http/bash/common.sh

args2var "$1"

! playerActive mpd && playerStop
# config.txt
if [[ ! -e /boot/kernel.img ]]; then
	cat << EOF > /boot/config.txt
disable_overscan=1
disable_splash=1
dtparam=sd_poll_once=on
dtoverlay=vc4-kms-v3d
max_usb_current=1
usb_max_current_enable=1
EOF
	usbMaxCurrent
else
	cat << EOF > /boot/config.txt
force_turbo=1
gpu_mem=32
dtoverlay=vc4-kms-v3d
over_voltage=2
EOF
fi
# cmdline.txt
headphones=snd_bcm2835.enable_headphones=1
if [[ -e /bin/firefox ]]; then
	sed -i "s/tty.*/tty3 quiet loglevel=0 logo.nologo vt.global_cursor_default=0 $headphones" /boot/cmdline.txt
	systemctl disable getty@tty1
	systemctl enable bootsplash localbrowser
else
	sed -i "s/tty.*/tty1 $headphones" /boot/cmdline.txt
fi
# accesspoint
sed -i -E -e 's/(Passphrase=).*/\1raudioap/
' -e 's/(Address=|Gateway=).*/\1192.168.5.1/
' /var/lib/iwd/ap/rAudio.ap
# css color
[[ -e $dirsystem/color ]] && rm $dirsystem/color && color
# nas
dirs=$( find -L $dirnas -mindepth 1 -maxdepth 1 -type d )
if [[ $dirs ]]; then
	while read dir; do
		umount -l "$dir"
		rmdir "$dir"
	done <<< $dirs
fi
sed -i '3,$ d' /etc/fstab
# mpd
mpc -q clear
mpc -q crossfade 0
find $dirmpdconf -maxdepth 1 -type l -exec rm {} \; # mpd.conf symlink
echo 'audio_buffer_size  "4096"' > $dirmpdconf/conf/buffer.conf
echo 'max_output_buffer_size  "8192"' > $dirmpdconf/conf/outputbuffer.conf
echo 'replaygain          "album"' > $dirmpdconf/conf/replaygain.conf
# smb
sed -i '/read only = no/ d' smbconf=/etc/samba/smb.conf
# shairport-sync
mv -f /etc/shairport-sync.conf{.default,}
# spotifyd
mv -f /etc/spotifyd.conf{.default,}
# hostname
$dirsettings/system.sh 'hostname
rAudio
CMD NAME'
systemctl -q disable bluetooth camilladsp mediamtx nfs-server powerbutton shairport-sync smb snapclient spotifyd upmpdcli
mv -f $dirdata/{addons,camilladsp,mpdconf} /tmp
[[ $KEEPLIBRARY ]] && mv -f $dirdata/{mpd,playlists,webradio} /tmp
rm -rf $dirdata $dirshareddata \
	/mnt/MPD/.mpdignore $dirnas/.mpdignore \
	/etc/modules-load.d/{loopback,raspberrypi}.conf /etc/modprobe.d/cirrus.conf /etc/X11/xorg.conf.d/99-raspi-rotate.conf
if [[ ! $KEEPNETWORK ]]; then
	profiles=$( ls -p /etc/netctl | grep -v / )
	if [[ $profiles ]]; then
		while read profile; do
			[[ $( netctl is-enabled "$profile" ) == enabled ]] && netctl disable "$profile"
			rm "/etc/netctl/$profile"
		done <<< $profiles
	fi
fi

$dirsettings/system-datadefault.sh

mv -f /tmp/{addons,camilladsp,mpdconf} $dirdata
[[ $KEEPLIBRARY ]] && mv -f /tmp/{mpd,playlists,webradio} $dirdata
$dirbash/cmd-list.sh

$dirbash/shutdown.sh reboot
