#!/bin/bash

. /srv/http/bash/common.sh

. $dirsystem/rotaryencoder.conf

declare -A dev
declare -A param=(
	[gpio-key]="gpio=$pins label=PLAYCD keycode=200"           # button
	[rotary-encoder]="pin_a=$pina pin_b=$pinb relative_axis=1" # turn
)

for dt in gpio-key rotary-encoder; do
	dtoverlay $dt ${param[$dt]} &> /dev/null
	[[ $dt == gpio-key ]] && d=button || d=rotary
	for i in {1..3};do
		sleep 1
		path=$( compgen -G /dev/input/by-path/*$d* )
		[[ $path ]] && dev[$d]=$( realpath $path ) && break
	done
done

[[ -e $dirsystem/volumelimit ]] && . <( grep ^max $dirsystem/volumelimit.conf )
FN_VOLUME=$( < $dirshm/fn_volume )
case $FN_VOLUME in
	volumeMpd )
		dn=-$step # 1 or 2
		up=+$step
		FN() {
			volumeMpd $1
		}
		;;
	volumeBlueAlsa )
		dn=$step%-
		up=$step%+
		mac=$( < $dirshm/sink )
		FN() {
			amixer -MqD bluealsa:$mac sset A2DP $1 # volumeBlueAlsa not handle +/-
		}
		;;
	volumeCamilla )
		dn=-$step
		up=+$step
		FN() {
			val=$( volume.Camilla )
			volumeCamilla $(( val + $1 ))
		}
		;;
esac

file_dn=$dirshm/rotary_dn
file_up=$dirshm/rotary_up

action() {
	[[ ! -e $file_dn ]] && return
	
	rm -f $file_up $file_dn
	if [[ $1 == play ]]; then
		statePlay && ACTION=pause || ACTION=play
		playback
	else # longpress
		nextPrevious $1
	fi
}
# button -----------------------------------------------------------------------
evtest ${dev[button]} | while read line; do
	[[ $line != *value* ]] && continue
	
	# Event: time 1725184000.123456, type 1 (EV_KEY), code 164 (KEY_PLAYCD), value 0
	if [[ ${line: -1} == 1 ]]; then # ...value 1
		[[ -e $file_up ]] && continue   # BLOCK 2nd dn - already set ##1##
		
		touch $file_dn                  #####1 SET 1st dn
		( sleep 1 && action next ) &           ##1## LONG PRESS   > after 1s    > OFF ##2##,##3##
	else # ...value 0
		[[ ! -e $file_dn ]] && continue # BLOCK 1st,2nd up - already run ##1##
		
		if [[ ! -e $file_up ]]; then
			touch $file_up              #####2 SET 1st up (delay to keep playback state on double click)
			( sleep 0.4 && action play ) &     ##2## CLICK        > before 1s   > OFF ##1##
		else                            #####3 SET 2nd up
			action previous                    ##3## DOUBLE CLICK > before 0.4s > OFF ##1##,##2##
		fi
	fi
done &

# turn -------------------------------------------------------------------------
evtest ${dev[rotary]} | while read line; do
	[[ $line != *value* ]] && continue
#....................................................................
	# Event: time 1788345418.446152, type 2 (EV_REL), code 0 (REL_X), value -1
	if [[ $line == *-1 ]]; then
		FN $dn
	else
		if [[ $max ]] && (( $max == $( volume.value ) )); then
			notify volumelimit 'Volume Limit' "Max: $max"
			continue
	#....................................................................
		fi
		FN $up
	fi
	volume.value push
done
