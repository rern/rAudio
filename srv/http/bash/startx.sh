#!/bin/bash

file=/proc/bus/input/devices
if ! grep -q "Handlers=.*mouse" $file \
	|| grep -q -m1 'Name=.*[Tt]ouch' $file \
	|| grep -q -m1 'ABS=' $file; then
	cursor=-nocursor
fi
exec /usr/bin/startx /srv/http/bash/settings/features.sh startx -- $cursor
