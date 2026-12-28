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
lines=$( sed -n -E '/^   *|Loopback/! {s/^ |\[.*- //g; s/vc4-hdmi-*/vc4hdmi/; p}' /proc/asound/cards ) # N name_of_card
while read hdmi; do # verify hdmi device with audio
	! grep -q '^eld_valid *1' /proc/asound/$hdmi/eld* && lines=$( grep -v $hdmi <<< $lines )
done < <( grep vc4hdmi <<< $lines | cut -d' ' -f2 )
lines=$( sed 's/bcm2835/On-board/; s/vc4hdmi/HDMI/' <<< $lines )
while read line; do
	CARD=${line:0:1}
	[[ $line != *On-board* && $outputdevice ]] && NAME=$outputdevice || NAME=${line:2} # last card - not on-board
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
	LISTDEVICE+=', "'$NAME'": "hw:'$CARD'"'
done <<< $lines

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
echo "{ ${LISTDEVICE:1} }" > $dirshm/devices
file=$dirsystem/mixernone
[[ $MIXERTYPE == none || ( ! $MIXER && -e $dirsystem/camilladsp ) ]] && touch $file || rm -f $file
