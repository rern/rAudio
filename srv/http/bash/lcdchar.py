#!/bin/python

import sys
import json

with open( '/srv/http/data/system/lcdchar.json' ) as f: CONF = json.load( f )
locals().update( CONF ) # INF, COLS, CHARMAP, BACKLIGHT, [ ADDRESS, CHIP | P* ... ]
ROWS   = COLS < 20 and 2 or 4
cmA00  = CHARMAP == 'A00'

if INF == 'i2c':
    from RPLCD.i2c import CharLCD
    LCD = CharLCD( cols=COLS, rows=ROWS, charmap=CHARMAP
                 , address=ADDRESS, i2c_expander=CHIP )
else:
    from RPLCD.gpio import CharLCD
    from RPi import GPIO
    GPIO.setwarnings( False )
    LCD = CharLCD( cols=COLS, rows=ROWS, charmap=CHARMAP
                 , numbering_mode=GPIO.BOARD, pin_rs=PIN_RS, pin_rw=PIN_RW, pin_e=PIN_E, pins_data=[ P0, P1, P2, P3 ] )

pause  = (
    0b00000,
    0b11011,
    0b11011,
    0b11011,
    0b11011,
    0b11011,
    0b00000,
    0b00000,
)
play   = (
    0b10000,
    0b11000,
    0b11100,
    0b11110,
    0b11100,
    0b11000,
    0b10000,
    0b00000,
)
stop   = (
    0b00000,
    0b11111,
    0b11111,
    0b11111,
    0b11111,
    0b11111,
    0b00000,
    0b00000,
)
logol  = (
    0b11111,
    0b11011,
    0b11011,
    0b00000,
    0b11011,
    0b11011,
    0b11111,
    0b11111,
)
logor  = (
    0b01110,
    0b10110,
    0b10110,
    0b01110,
    0b01110,
    0b10110,
    0b11010,
    0b11100,
)
dot    = (
    0b00000,
    0b00000,
    0b00000,
    0b00011,
    0b00011,
    0b00000,
    0b00000,
    0b00000,
)
char   = [ pause, play, stop, logol, logor, dot ]
for i in range( 6 ):
    LCD.create_char( i, char[ i ] )

ICON   = {
      'pause' : '\x00 '
    , 'play'  : '\x01 '
    , 'stop'  : '\x02 '
}
RA     = '\x03\x04'
DOTS   = '\x05  \x05  \x05'
RN     = '\r\n'

SPACES = ' ' * ( ( COLS - 6 ) // 2 + 1 )
LOGO   = ROWS > 2 and RN or ''
LOGO  += SPACES + RA + RN + SPACES +'rAudio'

argvL  = len( sys.argv )
if argvL == 2: # 1 argument
    val = sys.argv[ 1 ]
    if val == 'off': # backlight off
        LCD.backlight_enabled = False
    elif val == 'logo':
        LCD.write_string( LOGO )
    elif val == 'clear':
        LCD.clear()
    else:            # string
        LCD.cursor_pos = ( ROWS - 1, 0 )
        LCD.write_string( val )
    LCD.close()
    sys.exit()
# --------------------------------------------------------------------
import asyncio
import os
import time

if cmA00:
    import unicodedata
    def normalize( str ):
        return ''.join( c for c in unicodedata.normalize( 'NFD', str )
                        if unicodedata.category( c ) != 'Mn' )

def backlightOff():
    time.sleep( 60 )
    LCD.backlight_enabled = False
    LCD.close()
    sys.exit()
# --------------------------------------------------------------------
def second2hms( sec ):
    h, r = divmod( sec, 3600 )
    m, s = divmod( r, 60 )
    if h: return f"{h}:{m:02d}:{s:02d}"
    
    if m: return f"{m}:{s:02d}"
    
    return f"{s}"
def volumeString( v ):
    return ( '   ' + v )[ len( v ): ]
async def volumeLoop():
    global COLS, LCD, ROWS
    file_volume = '/srv/http/data/shm/volume'
    while True:
        if os.path.exists( file_volume ):
            with open( file_volume ) as f:
                LCD.cursor_pos = ( ROWS - 1, COLS - 3 )
                LCD.write_string( volumeString( f.read() ) )
            os.remove( file_volume )
        await asyncio.sleep( 1 )
async def elapsedLoop():
    global COLS, LCD, ROWS, elapsed, play, time_hms, timestamp
    if not play: return
    
    row            = ROWS - 1
    width          = COLS - 5
    LCD.cursor_pos = ( row, 0 )
    LCD.write_string( ICON[ 'play' ] )
    elapsed       += round( ( time.time() * 1000 - timestamp ) / 1000 )
    time_mon       = time.monotonic()

    while True:
        time_mon      += 1.0
        
        LCD.cursor_pos = ( row, 2 )
        elapsed_hms    = second2hms( elapsed ) + time_hms
        LCD.write_string( elapsed_hms.ljust( width ) )
        elapsed       += 1
        
        sleep_time     = time_mon - time.monotonic() # keep 1s - no drift by running codes
        if sleep_time > 0: await asyncio.sleep( sleep_time )

with open( '/srv/http/data/shm/status.json' ) as f: STATUS = json.load( f )

if 'station' not in STATUS: STATUS[ 'station' ] = ''

for k in [ 'Album', 'Artist', 'file', 'station', 'Title' ]: # no v[ :COLS ] - elapsed, play, state, Time, timestamp, volume, webradio
    v = k in STATUS and STATUS[ k ] or ''
    if v:
        if cmA00: v = normalize( v )
        STATUS[ k ] = v[ :COLS ]
locals().update( STATUS )

if 'webradio' in STATUS and webradio:
    if station:
        if not Album:  Album  = Artist and '('+ station +')' or file
        if not Artist: Artist = station
    else:
        if not Album:  Album  = file
elif ( not Title or not Album ) and file:
    from pathlib import Path
    
    path = Path( file )
    if not Title: Title = path_obj.stem        # filename
    if not Album: Album = path_obj.parent.name # dir
        
if not Artist: Artist = DOTS
if not Title:  Title  = DOTS
if not Album:  Album  = DOTS

if ROWS == 2:
    if play: lines = Title
else:
    lines = Artist + RN + Title + RN + Album

if Time:
    slash    = COLS > 16 and ' / ' or '/'
    time_hms = second2hms( Time )
else:
    slash    = ''
    time_hms = ''

if state == 'stop':
    progress = time_hms
else:
    time_hms    = slash + time_hms
    elapsed_hms = elapsed and second2hms( elapsed ) or ''
    progress    = elapsed_hms + time_hms
    
progress = ( progress + ' ' * COLS )[ :COLS - 5 ] + volumeString( str( volume ) )
LCD.write_string( lines + RN + ICON[ state ] + progress )
if BACKLIGHT and not play: backlightOff()

async def main():
    await asyncio.gather( volumeLoop(), elapsedLoop() )

asyncio.run( main() )
