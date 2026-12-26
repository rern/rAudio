#!/bin/bash

[[ $0 == *settings* ]] && . /srv/http/bash/settings/common.sh

dirbash=/srv/http/bash
dirsettings=$dirbash/settings
dirdata=/srv/http/data
dirbackup=$dirdata/backup
for d in NAS SD USB; do
	printf -v dir${d,,} '%s' /mnt/MPD/$d
done
dirshareddata=$dirnas/data
filesharedip=$dirshareddata/sharedip
while read dir; do
	printf -v dir$dir '%s' $dirdata/$dir
done < <( ls $dirdata )
file_volumemute=$dirsystem/volumemute
https_addonslist=https://github.com/rern/rAudio-addons/raw/main/addonslist.json
# args2var "\
#	command
#	v1
#	v2
#	CMD k1 k2 ..."
#
# convert multiline to variables:
#	${args[0]}=CMD
#	${args[1]}=v1
#	${args[2]}=v2
#	...
# if 'OFF'   / not set
#	ON=      / ON=true
#	TF=false / TF=true
#
# if 'CMD k1 k2 ...' set (CFG - also save to file)
#	k1=v1
#	k2=v2
#	...
alphaNumeric() {
	tr -dc [:alnum:] <<< ${@,,}
}
appendSortUnique() {
	local data file lines
	file=$1
	shift
	data=$@
	[[ ! -e $file ]] && echo "$data" > $file && return
#...............................................................................
	lines="\
$( < $file )
$data"
	sort -u <<< $lines > $file
}
args2var() { # $2 $3 ... if any, still valid
	local argslast CFG CMD_CFG_OFF conf i k keys kL v
	readarray -t args <<< $1
	CMD=${args[0]}
	argslast=${args[@]: -1}
	CMD_CFG_OFF=${argslast:0:3}
	[[ $CMD_CFG_OFF == OFF ]] && TF=false && return
#...............................................................................
	ON=true
	TF=true
	[[ ! $CMD_CFG_OFF =~ ^(CMD|CFG)$ ]] && return
#...............................................................................
	keys=( $argslast )
	[[ $CMD_CFG_OFF == CFG ]] && CFG=1
	kL=${#keys[@]}
	for (( i=1; i < kL; i++ )); do
		k=${keys[i]}
		v=${args[i]}
		[[ $v == false ]] && v=
		printf -v $k '%s' "$v"
		if [[ $CFG ]]; then
			if [[ $v ]]; then
				v=$( quoteEscape $v )
				[[ $v =~ \ |\"|\'|\`|\<|\> ]] && v='"'$v'"' # quote if contains space " ' ` <
			fi
			conf+=${k,,}'='$v$'\n'
		fi
	done
	[[ $CFG ]] && echo -n "$conf" > $dirsystem/$CMD.conf
}
audioCDtrack() {
	songpos=$( mpc status %songpos% )
	[[ $( mpc -f %file% playlist | sed -n "$songpos p" ) == cdda* ]] && return 0
}
audioCDplClear() {
	local cdtracks
	mpc -q stop
	cdtracks=$( mpc -f %file%^%position% playlist | grep ^cdda: | cut -d^ -f2 )
	if [[ $cdtracks ]]; then
		notify audiocd Playlist 'CD tracks removed.'
		mpc -q del $cdtracks
		pushPlaylist
	fi
}
cdVendorModel() {
	local model vendor
	read -r vendor < /sys/class/block/sr0/device/vendor
	read -r model  < /sys/class/block/sr0/device/model
	if [[ ! $vendor && ! $model ]]; then
		echo 'CD drive'
	elif [[ $vendor && $model ]]; then
		echo $vendor - $model
	else
		echo $vendor$model
	fi
}
color() {
	filecss=/srv/http/assets/css/colors.css
	css=$( < $filecss )
	hslcd=$( sed -n '/^\t*--cd/ {s/.*(//; s/[^0-9,]//g; s/,/ /g; p}' <<< $css )
	cd=( $hslcd )
	ml=$( sed -n '/^\t*--ml/ {s/.*ml/,/; s/ .*//; p}' <<< $css )
	[[ $LIST ]] && echo '{
  "cd"     : { "h": '${cd[0]}', "s": '${cd[1]}', "l": '${cd[2]}' }
, "custom" : '$( [[ -e $dirsystem/color ]] && echo true || echo false )'
, "ml"     : [ '${ml:1}' ]
}' && return
#...............................................................................
	filecolor=$dirsystem/color
	if [[ $HSL ]]; then
		echo $HSL > $filecolor
		HSL=( $HSL )
	else
		[[ $RESET ]] && rm -f $filecolor
		if [[ -e $filecolor ]]; then
			HSL=( $( < $filecolor ) )
		else
			HSL=( $hslcd )
			DEFAULT=1
		fi
	fi
	h=${HSL[0]}
	s=${HSL[1]}
	l=${HSL[2]}
	regex="\
s/(--h *: ).*/\1$h;/
s/(--s *: ).*/\1$s%;/"
	for m in ${ml//,/ }; do
		L=$(( l + m - 35 ))
		regex+="
s/(--ml$m *: ).*/\1$L%;/"
	done
	sed -E "$regex" <<< $css > $filecss
	iconsvg=/srv/http/assets/img/icon.svg
	cm="($h,$s%,$l%)"
	sed -i -E "s|(rect.*hsl).*;|\1$cm;|; s|(path.*hsl)[^,]*|\1($h|" $iconsvg
	sed -E 's/(path.*)75%/\190%/' $iconsvg | magick -density 96 -background none - ${iconsvg/svg/png}
	[[ ! $color ]] && color=true
	color='{
  "cg"    : "hsl('$h',3%,75%)"
, "cm"    : "hsl'$cm'"
, "color" : '$( [[ $DEFAULT ]] && echo false || echo true )'
, "hsl"   : { "h": '$h', "s": '$s', "l": '$l' }
, "ml"    : [ '${ml:1}' ]
}'
	pushData color "$color"
	splashRotate
	sed -i -E "s/^(.hreficon.*v=).*(.';)/\1$( date +%s )\2/" /srv/http/common.php
}
countMnt() {
	local counts d dir dirL list lsdir mpdignore path
	for dir in NAS NVME SATA SD USB; do
		list=false
		path=/mnt/MPD/$dir
		lsdir=$( ls $path 2> /dev/null )
		if [[ $lsdir ]]; then
			mpdignore=$path/.mpdignore
			if [[ -e $mpdignore ]]; then
				dirL=$( wc -l <<< $lsdir )
				while read d; do
					grep -q "^$d$" <<< $lsdir && (( dirL-- ))
				done < $mpdignore
				(( $dirL > 0 )) && list=true
			else
				list=true
			fi
		fi
		counts+='
, "'${dir,,}'" : '$list
	done
	echo "$counts"
}
countRadio() {
	local counts dir files list
	> $dirmpd/radio
	for dir in $dirwebradio $dirdabradio; do
		[[ ! -e $dir ]] && continue

		files=$( find -L $dir -type f -name data )
		counts+='
, "'${dir: -8}'" : '$( wc -l <<< $files )
		while read file; do
			list+="
$( head -n 1 "$file" )^^$( dirname "$file" )"
		done <<< $files
	done
	echo "$counts"
	awk NF <<< $list > $dirmpd/radio
}
coverFileLimit() { # from status-coverart.sh, status-dab.sh
	ls -t $dirshm/online/* 2> /dev/null \
		| tail -n +11 \
		| xargs rm -f --
}
dabDevice() {
	script /dev/null -qc 'timeout 0.1 rtl_test -t' # force capture all std
}
data2json() {
	local json page
	page=$( basename ${0/-*} )
	[[ $page == status ]] && page='"page" : false' || page='"page" : "'$page'"'
	json="\
{
  $page$1
}"
	json=$( data2jsonPatch "$json" )
	if [[ $2 ]]; then
		pushData refresh "$json"
	else
		echo "$json"
	fi
}
dir2path() {
	if [[ $1 == /* ]]; then
		echo "$1"
	elif [[ $1 == [NSU]* ]]; then
		echo "/mnt/MPD/$1"
	else
		line=$( grep -m1 ^$1 $dirmpd/radio )
		echo "${line/*^}"
	fi
}
equalizer() { # shell mixer: sudo -u [mpd|root] alsamixer -D equal
	freq=( 31 63 125 250 500 1 2 4 8 16 )
	v=( $VALUES )
	for (( i=0; i < 10; i++ )); do
		(( i < 5 )) && unit=Hz || unit=kHz
		band=( "0$i. ${freq[i]} $unit" )
		sudo -u $USR amixer -MqD equal sset "$band" ${v[i]}
	done
}
getVar() { # var=value
	[[ ! -e $2 ]] && echo false && return
#...............................................................................
	case ${2: -4} in
		json ) sed -n -E '/'$1'/ {s/.*: "*|"*,*$//g; p; q}' "$2";;                   # /var: value/ > value
		.yml )
			if [[ $1 != *.* ]]; then
				sed -n '/^\s*'$1':/ {s/^.*: \+//; p; q}' "$2"                        # /var: value/ > value
			else
				local a b
				a=${1/.*}
				b=${1/*.}
				sed -n '/^\s*'$a':/,/^\s*'$b':/ {/'$b'/! d; s/^.*: \+//; p; q}' "$2" # /var1:/,/var2: value/ > value
			fi
			;;
		* )
			local data line var
			data=$( < "$2" )
			line=$( grep -m1 ^$1= <<< $data )                                    # var=
			[[ ! $line ]] && grep -m1 -q [[:alnum:]]= <<< $data && return
#...............................................................................
			[[ ! $line ]] && line=$( grep -m1 -E "^${1// /|^}" <<< $data )       # var
			[[ ! $line ]] && line=$( grep -m1 -E "^\s*${1// /|^\s*}" <<< $data ) #     var
			[[ $line != *=* ]] && line=$( sed 's/ \+/=/' <<< $line )             # var value > var=value
			var=$( sed -E "s/.* *= *//; s/^[\"']|[\"'];*$//g" <<< $line )        # var=value || var = value || var="value"; > value
			[[ $var ]] && quoteEscape $var || echo $3
			;;
	esac
}
imageCacheBust() {
	sed -i -E "s/^(.hash *= ).*/\1'?v=$1';/" /srv/http/function.php
}
ipAddress() {
	$dirbash/status -I $1
}
ipSharedData() {
	local self
	self=$( ipAddress )
	grep -v $self $filesharedip
}
killProcess() {
	local filepid
	filepid=$dirshm/pid$1
	if [[ -e $filepid ]]; then
		kill -9 $( < $filepid ) &> /dev/null
		rm $filepid
	fi
}
libraryRandom() {
	local ab cuefile dir dirlast mpcls plL range
	dir=$( shuf -n 1 $dirmpd/album | cut -d^ -f7 )
	dirlast=$( dirname "$( mpc -f %file% playlist | tail -n 1 )" )
	if [[ $dir == $dirlast ]]; then # force different album
		[[ $( sed -n '$p' $dirmpd/album ) == $dir ]] && ab=B1 || ab=A1
		dir=$( grep -$ab "\^$dir$" $dirmpd/album | head -n 1 | cut -d^ -f7 )
	fi
	if [[ -s $dirsystem/librandom ]]; then # album
		mpc -q add "$dir"
	else
		mpcls=$( mpc ls "$dir" )
		cuefile=$( grep -m1 '\.cue$' <<< $mpcls )
		if [[ $cuefile ]]; then
			plL=$(( $( grep -c '^\s*TRACK' "/mnt/MPD/$cuefile" ) - 1 ))
			range=$( shuf -i 0-$plL -n 1 )
			mpc --range=$range load "$cuefile"
		else
			mpc -q add "$( shuf -n 1 <<< $mpcls )"
		fi
	fi
}
lineCount() {
	[[ -e $1 ]] && awk NF "$1" | wc -l || echo 0
}
mkdirRW() {
	[[ -e $1 ]] && return
	
	mkdir $1
	chmod 777 $1
}
mpcUpdate() {
	killProcess cmdlist
	date +%s > $dirmpd/updatestart
	pushData mpdupdate '{ "updating": true }'
	if [[ $1 ]]; then
		[[ $1 ]] && ACTION=$1
		[[ $2 ]] && PATHMPD=$2
		echo "$PATHMPD" > $dirmpd/updating
	else
		if [[ -s $dirmpd/updating ]]; then # update not finished when reboot
			ACTION=update
			PATHMPD=$( < $dirmpd/updating )
		else
			ACTION=rescan
		fi
	fi
	[[ ! -e $dirmpd/mpd.db ]] && ACTION=rescan
	[[ $PATHMPD == */* ]] && mpc -q $ACTION "$PATHMPD" || mpc -q $ACTION $PATHMPD # NAS SD USB all(blank) - no quotes
}
netDevice() {
	ls /sys/class/net | grep ^$1 | tail -n 1
}
nextPrevious() { # rotaryencoder.sh, bluetooth-button.sh
	! playerActive mpd && return
	
	local length POS
	read length POS state < <( mpc status '%length% %songpos% %state%' )
	if [[ $1 == previous ]]; then
		(( $POS == 1 )) && POS=$length || (( POS-- ))
	else
		(( $POS == $length )) && POS=1 || (( POS++ ))
	fi
	[[ $state == playing ]] && ACTION=play
	skip
}
nfsServerActive() {
	systemctl -q is-active nfs-server && return 0
}
notify() { # icon title message delayms
	local data delay icon json message title
	if [[ $4 ]]; then
		delay=$4
	else
		[[ ${1: -5} == 'blink' ]] && delay=-1 || delay=3000
	fi
	icon=$1
	title=$( quoteEscape $2 )
	message=$( quoteEscape $3 )
	pushWebsocket notify '{ "icon": "'$icon'", "title": "'$title'", "message": "'$message'", "delay": '$delay' }'
}
playerActive() {
	[[ $( < $dirshm/player ) == $1 ]] && return 0
}
playback() {
	(( $( mpc status %length% ) == 0 )) && return
#...............................................................................
	if ! playerActive mpd; then
		playerStop
		return
#...............................................................................
	fi
	radioStop
	[[ $1 ]] && ACTION=$1 # rotaryencoder.sh, bluetooth-button.sh
	if [[ $ACTION == play ]]; then
		mpc -q play $POS
		if audioCDtrack; then
			touch $dirshm/cdstart
			( sleep 20 && rm -f $dirshm/cdstart ) &
			notify 'audiocd blink' 'Audio CD' 'Start play ...'
			for i in {0..20}; do
				[[ $( mpc status %currenttime% ) == 0:00 ]] && sleep 1 || break
			done
			rm -f $dirshm/cdstart
			pushStatus
		fi
		if [[ -e $dirshm/relayson ]]; then
			grep -q -m1 ^timeron=true $dirsystem/relays.conf && $dirbash/relays-timer.sh &> /dev/null &
		fi
	else
		[[ $ACTION == stop ]] && scrobbleOnStop mpd
		mpc -q $ACTION
	fi
	[[ ! -e $dirsystem/snapclientserver ]] && return
#...............................................................................
	# snapclient
	if [[ $ACTION == play ]]; then
		sleep 2 # fix stutter
		action=start
		systemctl start snapclient
	else
		systemctl stop snapclient
	fi
}
playerStart() {
	local player service
	player=$1
	echo $1 > $dirshm/player
	radioStop
	mpc -q stop
	case $player in
		airplay )   service=shairport-sync;;
#		bluetooth ) service=bluetoothd;;
		spotify )   service=spotifyd;;
		upnp )
					service=upmpdcli
					touch $dirshm/upnp;;
	esac
	[[ $service ]] && serviceIO $service
}
playerStop() {
	local player
	player=$( < $dirshm/player )
	echo mpd > $dirshm/player
	scrobbleOnStop $player
	case $player in
		airplay )
			systemctl stop shairport # metadata
			systemctl restart shairport-sync
			rm -f $dirshm/{coverart,elapsed,timestamp}
			;;
		bluetooth )
			rm -f $dirshm/{sink,source,source_dbus}
			systemctl restart bluetooth
			;;
		mpd )
			radioStop
			mpc -q stop
			[[ -e $dirshm/skip ]] && return
#...............................................................................
			;;
		snapcast )
			$dirbash/snapclient.sh stop
			;;
		spotify )
			[[ ! $1 ]] && systemctl restart spotifyd # $1 disconnected by source device
			;;
		upnp )
			systemctl stop upmpdcli
			mpc -q clear
			rm -f $dirshm/upnp
			systemctl start upmpdcli
			;;
	esac
	pushStatus
	if [[ -e $dirshm/relayson ]] && grep -q timeron=true $dirsystem/relays.conf; then
		$dirbash/relays-timer.sh &> /dev/null &
	fi
}
plClear() {
	radioStop
	mpc -q clear
	rm -f $dirsystem/librandom
	pushData playlist '{ "blank": true }'
	pushStatus
}
pushData() { # send to websocket.py (server)
	local channel data dir
	channel=$1
	data=$( sed 's/: *,/: false,/g; s/: *}$/: false }/' <<< ${@:2} ) # $2 - end: empty value > false
	pushWebsocket $channel $data
	[[ ! -e $filesharedip || ' bookmark coverart display order mpdupdate playlists radiolist ' != *" $channel "* ]] && return
#...............................................................................
	if [[ $channel == coverart ]]; then
		dir=$( jq .coverart <<< $data | sed 's|%2F|/|g' | cut -d/ -f3 )
		[[ ' MPD bookmark webradio ' != *" $dir "* ]] && return
#...............................................................................
	elif [[ $channel == mpdupdate && $data != '{ "updating": true }' ]]; then # update done
		data='{ "filesh": [ "cmd.sh", "shareddataupdate" ] }'
	else
		data='{ "channel": "'$channel'", "data": '$( tr -d '\n' <<< $data )' }'
	fi
	$dirbash/status -B "$data"
}
pushNfsServer() {
	$dirbash/status -B '{ "channel": "nfsserver", "data": { "online": '$1' } }'
}
pushPlaylist() {
	local b buffer data
	[[ -e $dirshm/pushplaylist ]] && return
#...............................................................................
	touch $dirshm/pushplaylist
	if [[ $( mpc status %length% ) == 0 ]]; then
		pushData playlist '{ "blank": true }'
	else
		if [[ -e $dirshm/playlist ]]; then
			data='{ "channel": "playlist", "data": '$( < $dirshm/playlist )' }'
			bytes=$( printf '%s' "$data" | wc -c )
			(( $bytes > 65536 )) && buffer="-B $(( bytes + 100 ))"
			websocat --text $buffer ws://127.0.0.1:8080 <<< $data
		else
			php /srv/http/playlist.php current push
		fi
	fi
	( sleep 1 && rm -f $dirshm/pushplaylist ) &
}
pushRadioList() {
	pushData radiolist '{ "type": "webradio" }'
}
pushRefresh() {
	local page pages
	pages=${@:-$( basename $0 .sh )}
	for page in $pages; do
		$dirsettings/$page-data.sh push
	done
}
pushStatus() {
	$dirbash/status-push.sh
}
pushWebsocket() {
	local data
	data='{ "channel": "'$1'", "data": '$( tr -d '\n' <<< ${@:2} )' }'
	$dirbash/status -P "$data"
}
quoteEscape() { # backtick ` - no need to escape for json
	echo "${@//\"/\\\"}"
}
radioStop() {
	[[ ! -e $dirshm/radio ]] && return
#...............................................................................
	mpc -q stop
	systemctl stop radio
	[[ -e /etc/systemd/system/dab.service ]] && systemctl stop dab
	rm -f $dirshm/radio
	pushStatus
}
scrobble() {
	readarray -t data <<< $1
	Artist=${data[0]}
	Title=${data[1]}
	Time=${data[2]}
	elapsed=${data[3]}
	webradio=${data[4]}
	[[ ! $Artist || ! $Title || $webradio == true || "$( < $dirshm/scrobbled )" == "$Artist$Title" ]] && return
#...............................................................................
	(( $Time < 30 || ( $elapsed < 240 && $elapsed < $(( Time / 2 )) ) )) && return
#...............................................................................
	$dirbash/scrobble.sh "cmd
$Artist
$Title
CMD ARTIST TITLE" &> /dev/null &
}
scrobbleOnStop() {
	[[ ! -e $dirsystem/scrobble ]] && return
	
	[[ $1 != mpd ]] && grep -q $1=$ $dirsystem/scrobble.conf && return
	
	scrobble "$( $dirbash/status -s | jq -r .Artist,.Title,.Time,.elapsed,.webradio )"
}
serviceIO() {
	for pid in $( pgrep $1 ); do
		ionice -c 0 -n 0 -p $pid &> /dev/null
		renice -n -19 -p $pid &> /dev/null
	done
}
skip() { # context.js, nextPrevious
	radioStop
	[[ $( mpc current ) == cdda* ]] && notify 'audiocd blink' 'Audio CD' 'Change track ...'
	mpc -q play $POS
	[[ $ACTION != play ]] && mpc -q stop
	[[ -e $dirsystem/librandom ]] && libraryRandom || $dirbash/status-push.sh
}
splashRotate() {
	local dirimg rotate
	dirimg=/srv/http/assets/img
	. <( grep ^rotate $dirsystem/localbrowser.conf )
	[[ $rotate == 0 ]] && return
#...............................................................................
	magick \
		-density 48 \
		-background none $dirimg/icon.svg \
		-rotate $rotate \
		-gravity center \
		-background '#000' \
		-extent 1920x1080 \
		$dirimg/splash.png
}
statePlay() {
	test $( jq .play $dirshm/status.json ) == true
}
urldecode() { # for webradio url to filename
	: "${*//+/ }"
	echo -e "${_//%/\\x}"
}
usbVendorModel() {
	lsblk -no PATH,VENDOR,MODEL | grep -v '\s$'
}
volume() {
	local diff type val values
	[[ ! $CURRENT ]] && CURRENT=$( volume.value )
	[[ $TYPE == dragpress ]] && DRAG_PRESS=1
	if [[ ! $DRAG_PRESS ]]; then
		if [[ $TYPE == mute && $TARGET == 0 ]]; then
			volume.push $CURRENT mute
			echo $CURRENT > $file_volumemute
		else
			volume.push $TARGET unmute
		fi
	fi
	diff=$(( TARGET - CURRENT ))
	diff=${diff#-}
	if (( $diff < 5 )); then
		$FN_VOLUME $TARGET "$CONTROL"
	else
		(( $CURRENT < $TARGET )) && incr=5 || incr=-5
		values=( $( seq $(( CURRENT + incr )) $incr $TARGET ) )
		(( $diff % 5 )) && values+=( $TARGET )
		for val in "${values[@]}"; do
			$FN_VOLUME $val "$CONTROL"
			sleep 0.2
		done
	fi
	[[ $FN_VOLUME == volumeMpd ]] && alsactl store
}
volumeBlueAlsa() {
	amixer -MqD bluealsa:$2 sset A2DP $1%
}
volumeCamilla() {
	db=$( awk -v pct=$1 -v min=-60 -v max=0 '
			BEGIN {
				min *= 100; max *= 100               # to centidB
				norm = pct / 100
				if (norm < 0) norm = 0
				if (norm > 1) norm = 1
				range = max - min
				if (range <= 2400) {                 # <=24dB -> linear scale
					db = min + norm * range
				} else {
					min_norm = 10 ^ ((min - max) / 6000.0)
					scaled = norm * (1 - min_norm) + min_norm
					db = max + 6000.0 * log(scaled) / log(10)
				}
				printf "%.1f\n", db / 100
			}' ) # % > db
	$dirbash/status -c '{ "SetVolume": '$db' }' &> /dev/null
}
volumeMpd() {
	mpc -q volume $1
}
volumeMpdRestore() {
	[[ -e $dirsystem/camilladsp ]] && return
	
	local db file_volume
	file_volume=$dirsystem/volume
	if [[ -e $file_volume ]]; then
		val=$( < $file_volume )
		volumeMpd $val
		volume.push $val refresh
		rm -f $file_volume
	fi
	[[ ! $MAC ]] && return
	 # save bluetooth volume
	db=$( sed -n -E '/'${TYPE/bt}']$/,/^Volume/ {/^Volume/ {s/.*=|;.*//g; p; q}}' /var/lib/bluealsa/$MAC )
	awk -v db=$db '
			BEGIN {
				s = int( 127 * 2^( db / 1000 ) + 0.5 )
				if ( s > 127 ) s = 127
				if ( s < 0 )   s = 0
			}
			s >= $1 && s <= $2 {
				db = ( $2 == $1 ) ? $3 : $3 + int( ( $4 - $3 ) * ( s - $1 ) / ( $2 - $1 ) )
				min = -9600; max = 0
				if ( db <= min ) { print   0; exit }
				
				if ( db >= max ) { print 100; exit }
				
				if ( max - min <= 2400 ) {
					norm = ( db - min ) / ( max - min )
				} else {
					nmin =   10 ^ ( ( min - max ) / 6000 )
					norm = ( 10 ^ ( (  db - max ) / 6000 ) - nmin ) / ( 1 - nmin )
				}
				printf "%d\n", norm * 100 + 0.5
				exit
			}
		' <<< '0   1 -9600 -6988
			   2   3 -5988 -5403
			   4   5 -4988 -4666
			   6   8 -4399 -3984
			   9  13 -3806 -3277
			  14  21 -3163 -2580
			  22  35 -2504 -1837
			  36  59 -1788 -1081
			  60 100 -1048  -317
			 101 127  -324     0' > $dirsystem/$MAC # percent
}
volume.BlueAlsa() {
	local line val
	line=$( amixer -MD bluealsa | grep -m1 % ) # ...: Playback 0 [86%] [0.00dB] [on]
	val=${line#*[}
	echo ${val%%\%*}
}
volume.Camilla() {
	db=$( $dirbash/status -c GetVolume | jq .GetVolume.value )
	awk -v db=$db -v min=-60 -v max=0 '
		BEGIN {
			min *= 100; max *= 100; db *= 100   # to centidB
			range = max - min
			if (range <= 2400) {                # <=24dB -> linear scale
				norm = (db - min) / range
			} else {
				norm = 10 ^ ((db - max) / 6000.0)
				min_norm = 10 ^ ((min - max) / 6000.0)
				norm = (norm - min_norm) / (1 - min_norm)
			}
			if (norm < 0) norm = 0
			if (norm > 1) norm = 1
			p = norm * 100
			printf "%d\n", (p + (p >= 0 ? 0.5 : -0.5))
		}' # db > %
}
volume.Mpd() {
	mpc status %volume% | tr -cd '0-9'
}
volume.push() {
	local data type
	[[ $2 ]] && type='"type": "'$2'", '
	data='{ "channel": "volume", "data": { '$type'"val": '$1' } }'
	$dirbash/status -P "$data"
	[[ -e $dirsystem/lcdchar ]] && echo volume $1 > /tmp/lcdchar.fifo
	[[ $2 == mute ]] && return
	
	(( $1 > 0 )) && [[ -e $file_volumemute ]] && rm -f $file_volumemute
}
volume.set() {
	FN_VOLUME=$( < $dirshm/fn_volume )
	if [[ $FN_VOLUME == volumeBlueAlsa ]]; then
		volumeBlueAlsa $1 $( < $dirshm/sink )
	else
		$FN_VOLUME $1
	fi
}
volume.value() {
	local card line mixer val
	[[ ! $FN_VOLUME ]] && FN_VOLUME=$( < $dirshm/fn_volume )
	val=$( ${FN_VOLUME/volume/&.} )
	if [[ $1 ]]; then
		volume.push $val $1
	else
		echo $val
	fi
}
webradioCount() {
	local counts
	counts=$( grep -vE '{|radio|}' $dirmpd/counts | sed '$ s/,$//' )
	counts+=$( countRadio )
	echo '{ '${counts:1}' }' | jq -S > $dirmpd/counts
	pushRadioList
}
xExportEnv() {
	export DISPLAY=:0
	export XAUTHORITY=/root/.Xauthority
	[[ ! $1 ]] && return
#...............................................................................
	if [[ $1 == toggle ]]; then
		xset q | grep -m1 -q 'Monitor is On' && state=off || state=on
		echo Screen $state
	else
		state=$1
	fi
	xset dpms force $state
	pushData screenoff '{ "state": "'$state'" }'
}
