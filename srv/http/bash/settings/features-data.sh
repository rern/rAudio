#!/bin/bash

# shareddata:
#    [[ -e $filesharedip ]]                   = server + clients
#    nfsServerActive                          = Server rAudio
#    grep -m1 "$dirnas \+$dirnas" /etc/fstab  = client - Server rAudio
#    [[ -e $dirshareddata/source ]]           = client - other

. /srv/http/bash/common.sh

##########
data+=$( dataActive camilladsp nfs-server shairport-sync smb snapserver spotifyd upmpdcli )
##########
data+=$( dataEnabled \
			$dirmpdconf httpd.conf \
			$dirsystem ap audiocd autoplay equalizer login loginsetting lyrics dabradio mixernone multiraudio scrobble snapclientserver volumelimit \
			$dirshm nosound )
if systemctl -q is-enabled localbrowser; then
	systemctl -q is-active localbrowser && localbrowser=true || localbrowser=-1
fi
##########
data+='
, "hostname"     : "'$( hostname )'"
, "ip"           : "'$( ipAddress )'"
, "localbrowser" : '$localbrowser'
, "mixers"       : '$( [[ $( getVar mixer $dirshm/output ) ]] && echo true )'
, "nfsconnected" : '$( (( $( lineCount $filesharedip ) > 1 )) && echo true )'
, "shareddata"   : '$( sharedData )'
, "snapclient"   : '$( compgen -G $dirsystem/snapclient* > /dev/null && echo true  )'
, "ssid"         : "'$( routerSSID )'"
, "stoptimer"    : '$( [[ -e $dirsystem/stoptimer || -e $dirshm/pidstoptimer ]] && echo true )'
, "wlan"         : '$( exists $dirshm/wlan )

data2json "$data" $1
