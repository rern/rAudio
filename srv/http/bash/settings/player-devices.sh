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

outputdevice=$( getContent $dirsystem/audio-output )
i2sdevice=$( getContent $dirsystem/i2smodule )
while read -r CARD DEVICE NAME; do
	file_usbmixer=/proc/asound/card$CARD/usbmixer
	if [[ -e $file_usbmixer ]]; then
		usbmixer=$( sed -n -E '/^Card/ {s/^Card: | at .*//g; p}' $file_usbmixer )
		if [[ $usbmixer ]]; then
			NAME=$usbmixer
			if [[ $NAME == $outputdevice ]]; then
				usbcard=$CARD
				usbname=$NAME
			fi
		fi
	fi
	lastword=$( awk '{print $NF}' <<< $NAME )
	[[ $lastword == *-* && $lastword =~ ^[a-z0-9-]+$ ]] && NAME=$( sed 's/ [^ ]*$//' <<< $NAME )
	card_name+="$CARD^$NAME"$'\n'
	NAME_DEVICE+=', "'$NAME'": "'$DEVICE'"'
done < <( awk -v i2s="$i2sdevice" '
			/^[[:space:]]*[0-9]+[[:space:]]+\[/ && !/Loopback/ {
				match($0, /^[[:space:]]*([0-9]+)[[:space:]]+\[[^]]+\]:[[:space:]]*([^[:space:]]+) - [[:space:]]*(.+)$/, m)
				cards[++count] = m[1]
				drivers[count] = m[2]
				name = m[3]
				sub(/[[:space:]]+$/, "", name)
				names[count] = name
				if (name ~ /^vc4-hdmi/) hdmi_count++
			}
			END {
				for (i = 1; i <= count; i++) {
					name = names[i]
					if (name ~ /^vc4-hdmi/) {
						sub(/^vc4-hdmi-?/, "", name)
						device = "hdmi:CARD=vc4hdmi" name
						port = (name == "" ? 1 : name + 1)
						name = (hdmi_count == 1) ? "HDMI" : "HDMI " port
					} else {
						device = "hw:" cards[i]
						if (name ~ /^bcm2835/) {
							gsub(/bcm2835/, "On-board", name)
						} else if (drivers[i] != "USB-Audio" && i2s != "") {
							name = i2s
						}
					}
					printf "%s %s %s\n", cards[i], device, name
				}
			}' /proc/asound/cards )
echo "{ ${NAME_DEVICE:1} }" > $dirshm/devices
if [[ $usbcard ]]; then
	CARD=$usbcard
	NAME=$usbname
elif [[ $outputdevice ]]; then # otherwise last card
	c_n=$( grep "$outputdevice$" <<< $card_name )
	if [[ $c_n ]]; then
		CARD=${c_n/^*}
		NAME=$outputdevice
	else
		rm -f $dirsystem/audio-output # remove if not exist any more
	fi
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
file=$dirsystem/mixernone
[[ $MIXERTYPE == none || ( ! $MIXER && -e $dirsystem/camilladsp ) ]] && touch $file || rm -f $file
