#!/bin/bash

### included by <<< player-conf.sh
[[ ! $dirbash ]] && . /srv/http/bash/common.sh # if run directly

### aplay -l # avoid: depend on /etc/asound.conf
# card 1: Headphones [bcm2835 Headphones], device 0: bcm2835 Headphones [bcm2835 Headphones]

### cat /proc/asound/cards
# 0 [b1             ]: bcm2835_hdmi - bcm2835 HDMI 1
#                      bcm2835 HDMI 1
# 1 [Headphones     ]: bcm2835_headpho - bcm2835 Headphones
#                      bcm2835 Headphones
# 2 [Loopback       ]: Loopback - Loopback
#                      Loopback 1
# 3 [Device         ]: USB-Audio - Generic USB Audio Device
#                      Generic USB Audio Device at usb-0000:01:00.0-1.3, full speed

#>N [CARD_ID        ]: DEVICE_ID - NAME
#>hwaddress=hw:1,0 # or hw:Headphones:0

audio_output=$( getContent $dirsystem/audio-output ) # set by select devices
i2smodule=$( getContent $dirsystem/i2smodule )
devices=$( awk -v i2smodule="$i2smodule" '
				!/Loopback/ && match($0, /^ *([0-9]+) +\[[^]]+\]: *([^ ]+) - *(.+)$/, m) {
					sub(/ +$/, "", m[3])
					cards[++count] = m[1]
					drivers[count] = m[2]
					names[count]   = m[3]
					if (m[3] ~ /^vc4-hdmi/) hdmi_count++
				}
				END {
					for (i = 1; i <= count; i++) {
						name = names[i]
						if (name ~ /^vc4-hdmi/) {
							sub(/^vc4-hdmi-?/, "", name)
							device = "hdmi:CARD=vc4hdmi" name
							name   = (hdmi_count == 1) ? "HDMI" : "HDMI " name
						} else {
							device = "hw:" cards[i]
							if (name ~ /^bcm2835/) {
								gsub(/bcm2835/, "On-board", name)
							} else if (drivers[i] != "USB-Audio" && i2smodule != "") {
								name = i2smodule
							}
						}
						print cards[i], device, name
					}
				}' /proc/asound/cards )
while read card device name; do # 0 hw:0 On-board Headphones
	if [[ ! $USBDAC_ON ]]; then
		if [[ $name == $audio_output ]]; then
			CARD=$card
			NAME=$name
		fi
	fi 
	card_name+="$card^$name"$'\n'
	NAME_DEVICE+=', "'$name'": "'$device'"'
done <<< $devices
if [[ $USBDAC_ON ]]; then # $USBDAC_ON from player-conf.sh - last card
	read CARD DEVICE NAME < <( tail -n -1 <<< $devices )
elif [[ ! $CARD ]]; then # 1st card
	read CARD DEVICE NAME < <( head -n -1 <<< $devices )
fi
amixer=$( amixer -c $CARD scontents )
if [[ $amixer ]]; then
	amixer=$( grep -A1 ^Simple <<< $amixer \
				| sed 's/^\s*Cap.*: /^/' \
				| tr -d '\n' \
				| sed 's/--/\n/g' \
				| grep -v "'Mic'" )
	controls=$( grep -E 'volume.*pswitch|Master.*volume' <<< $amixer )
	[[ ! $controls ]] && controls=$( grep volume <<< $amixer )
	if [[ $controls ]]; then
		controls=$( cut -d"'" -f2 <<< $controls | sort -u )
		while read; do # no var name - use default REPLY to preserve trailing/all spaces
			LISTMIXER+=', "'$REPLY'"'
			[[ $REPLY == Digital ]] && MIXER=Digital
		done <<< "$controls"
		mixerfile="$dirsystem/mixer-$NAME"
		if [[ -e $mixerfile ]]; then # manual
			MIXER=$( < "$mixerfile" )
		elif [[ ! $MIXER ]]; then    # not Digital
			MIXER=$( head -n 1 <<< $controls )
		fi
	fi
fi
if [[ $LISTMIXER ]]; then
######## >
	echo "[ ${LISTMIXER:1} ]" > $dirshm/mixers
	echo "$MIXER" > $dirshm/amixercontrol
	MIXERTYPE=hardware
else
	rm -f $dirshm/{amixercontrol,mixers}
	file_mixer="$dirsystem/mixertype-$NAME"
	[[ -e $file_mixer ]] && MIXERTYPE=$( < "$file_mixer" ) || MIXERTYPE=none
fi
mixertypefile="$dirsystem/mixertype-$NAME"
[[ -e $mixertypefile ]] && MIXERTYPE=$( < "$mixertypefile" )
######## >
cat << EOF > $dirshm/output
card=$CARD
name="$NAME"
mixer="$MIXER"
mixertype=$MIXERTYPE
EOF
echo "{ ${NAME_DEVICE:1} }" > $dirshm/devices

file=$dirsystem/mixernone
[[ $MIXERTYPE == none || ( ! $MIXER && -e $dirsystem/camilladsp ) ]] && touch $file || rm -f $file
