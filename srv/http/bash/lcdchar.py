#!/bin/python

# rAudio character LCD
#   lcdchar.py                  playback status (runs until stopped)
#   lcdchar.py off|logo|clear   one-shot commands
#   lcdchar.py "some text"      one-shot: text on the last row

import json
import sys

FILE_CONF   = '/srv/http/data/system/lcdchar.json'
DIR_SHM     = '/srv/http/data/shm/'
FILE_STATUS = DIR_SHM +'status.json'
FILE_CHANGE = DIR_SHM +'change'   # flag: playback status changed
FILE_VOLUME = DIR_SHM +'volume'   # flag: contains the new volume
BACKLIGHT_OFF_DELAY = 60          # seconds not playing before backlight off

with open( FILE_CONF ) as f: CONF = json.load( f )
INF       = CONF[ 'INF' ]         # i2c | gpio
COLS      = CONF[ 'COLS' ]
CHARMAP   = CONF[ 'CHARMAP' ]
BACKLIGHT = CONF.get( 'BACKLIGHT' )   # True: turn off backlight when not playing
ROWS      = 2 if COLS < 20 else 4
cmA00     = CHARMAP == 'A00'

ONE_SHOT = len( sys.argv ) == 2   # off | logo | clear | text

if INF == 'i2c':
    from RPLCD.i2c import CharLCD
    pins = dict( address=CONF[ 'ADDRESS' ], i2c_expander=CONF[ 'CHIP' ] )
else:
    from RPLCD.gpio import CharLCD
    from RPi import GPIO
    GPIO.setwarnings( False )
    pins = dict( numbering_mode=GPIO.BOARD
               , pin_rs=CONF[ 'PIN_RS' ], pin_rw=CONF[ 'PIN_RW' ], pin_e=CONF[ 'PIN_E' ]
               , pins_data=[ CONF[ k ] for k in ( 'P0', 'P1', 'P2', 'P3' ) ] )

class KeepContent( CharLCD ):
    # RPLCD ends its init with clear(): the display is blank until the first draw.
    # Skip it - the old text stays until it is overwritten. The content cache is set to
    # "unknown" so every character is written once (a space must replace an old letter).
    keep = True
    def clear( self ):
        if not self.keep: return super().clear()

        self._cursor_pos = ( 0, 0 )
        self._content    = [ [ None ] * COLS for _ in range( ROWS ) ]

if ONE_SHOT: # logo / text / clear need a clean display
    LCD = CharLCD( cols=COLS, rows=ROWS, charmap=CHARMAP, **pins )
else:
    LCD = KeepContent( cols=COLS, rows=ROWS, charmap=CHARMAP, **pins )
    LCD.keep = False

# custom characters - not named play/pause/stop: those names are used for the playback state
GLYPH_PAUSE = (
    0b00000,
    0b11011,
    0b11011,
    0b11011,
    0b11011,
    0b11011,
    0b00000,
    0b00000,
)
GLYPH_PLAY  = (
    0b10000,
    0b11000,
    0b11100,
    0b11110,
    0b11100,
    0b11000,
    0b10000,
    0b00000,
)
GLYPH_STOP  = (
    0b00000,
    0b11111,
    0b11111,
    0b11111,
    0b11111,
    0b11111,
    0b00000,
    0b00000,
)
GLYPH_LOGOL = (
    0b11111,
    0b11011,
    0b11011,
    0b00000,
    0b11011,
    0b11011,
    0b11111,
    0b11111,
)
GLYPH_LOGOR = (
    0b01110,
    0b10110,
    0b10110,
    0b01110,
    0b01110,
    0b10110,
    0b11010,
    0b11100,
)
GLYPH_DOT   = (
    0b00000,
    0b00000,
    0b00000,
    0b00011,
    0b00011,
    0b00000,
    0b00000,
    0b00000,
)
GLYPHS = [ GLYPH_PAUSE, GLYPH_PLAY, GLYPH_STOP, GLYPH_LOGOL, GLYPH_LOGOR, GLYPH_DOT ]
for i, bitmap in enumerate( GLYPHS ):
    LCD.create_char( i, bitmap )

ICON   = {
      'pause' : '\x00 '
    , 'play'  : '\x01 '
    , 'stop'  : '\x02 '
}
RA     = '\x03\x04'
DOTS   = '\x05  \x05  \x05'
RN     = '\r\n'

SPACES = ' ' * ( ( COLS - 6 ) // 2 + 1 )
LOGO   = ( RN if ROWS > 2 else '' ) + SPACES + RA + RN + SPACES +'rAudio'
LOGO_LINES  = ( [ '' ] if ROWS > 2 else [] ) + [ SPACES + RA, SPACES +'rAudio' ]
LOGO_LINES += [ '' ] * ( ROWS - len( LOGO_LINES ) ) # same layout as LOGO, one string per row

if ONE_SHOT: # 1 argument
    val = sys.argv[ 1 ]
    if val == 'off':     # backlight off
        LCD.backlight_enabled = False
    elif val == 'logo':
        LCD.write_string( LOGO )
    elif val == 'clear':
        LCD.clear()
    else:                # string
        LCD.cursor_pos = ( ROWS - 1, 0 )
        LCD.write_string( val )
    LCD.close()
    sys.exit()
# --------------------------------------------------------------------
import asyncio
import contextlib
import os
import signal
import time
import unicodedata
from pathlib import Path
from types import SimpleNamespace

def clip( text ):
    # text -> fits one row; A00 charmap has no accented letters: drop the accents
    text = str( text or '' )
    if cmA00:
        text = ''.join( c for c in unicodedata.normalize( 'NFD', text )
                        if unicodedata.category( c ) != 'Mn' )
    return text[ :COLS ]
def flag( v ):
    return str( v ).lower() in ( 'true', '1' )
def num( v ):
    # seconds may arrive as 12.4 or "12.4" or null
    try:    return round( float( v ) )
    except ( TypeError, ValueError ): return 0
def second2hms( sec ):
    h, r = divmod( int( sec ), 3600 )
    m, s = divmod( r, 60 )
    if h: return f"{h}:{m:02d}:{s:02d}"

    if m: return f"{m}:{s:02d}"

    return f"{s}"
def volumeString( v ):
    # always 3 characters, right aligned - and never a newline from the file
    return '' if v in ( None, False ) else str( v ).strip().rjust( 3 )[ -3: ]
# --------------------------------------------------------------------
def emptyState():
    return SimpleNamespace( play=False, state='stop', lines=[ '' ] * ( ROWS - 1 )
                          , progress='', total='', elapsed=0, timestamp=0, volume='   ', logo=False )

def readStatus():
    with open( FILE_STATUS ) as f: s = json.load( f )
    g       = s.get
    if num( g( 'pllength' ) ) == 0: # empty playlist: logo
        return SimpleNamespace( play=False, state='stop', lines=LOGO_LINES, progress='', total=''
                              , elapsed=0, timestamp=0, volume=volumeString( g( 'volume' ) ), logo=True )
    Album   = g( 'Album' )   or ''
    Artist  = g( 'Artist' )  or ''
    file    = g( 'file' )    or ''
    play    = g( 'play' )
    Title   = g( 'Title' )   or ''
    state   = g( 'state' )
    station = g( 'station' ) or ''
    # fill empty fields - from the full file path, before anything is cut to COLS
    if flag( g( 'webradio' ) ):
        if station:
            if not Album:  Album  = f"({station})" if Artist else file
            if not Artist: Artist = station
        elif not Album:
            Album = file
    elif ( not Title or not Album ) and file:
        path  = Path( file )
        Title = Title or path.stem        # filename
        Album = Album or path.parent.name # dir
    Artist, Title, Album = [ clip( v ) or DOTS for v in ( Artist, Title, Album ) ]
    if ROWS == 2:
        lines = [ Title if play else '' ]
    else:
        lines = [ Artist, Title, Album ]

    Time    = num( g( 'Time' ) )
    elapsed = num( g( 'elapsed' ) )
    slash   = ( ' / ' if COLS > 16 else '/' ) if Time else ''
    total   = second2hms( Time ) if Time else ''
    if state == 'stop':
        progress = total
        total    = ''
    else:
        total    = slash + total
        progress = ( second2hms( elapsed ) if elapsed else '' ) + total
    return SimpleNamespace(
          elapsed   = elapsed
        , lines     = lines
        , logo      = False
        , play      = play
        , progress  = progress
        , state     = state
        , timestamp = num( g( 'timestamp' ) )
        , total     = total
        , volume    = volumeString( g( 'volume' ) )
    )
def draw( st ):
    for row, text in enumerate( st.lines ):
        LCD.cursor_pos = ( row, 0 )
        LCD.write_string( text.ljust( COLS )[ :COLS ] )
    if st.logo: return

    width          = COLS - 5
    LCD.cursor_pos = ( ROWS - 1, 0 )
    LCD.write_string( ICON.get( st.state, ICON[ 'stop' ] ) + st.progress.ljust( width )[ :width ] + st.volume.ljust( 3 ) )

async def loadStatus():
    for _ in range( 3 ):
        try:
            return readStatus()
        except ( OSError, ValueError ): # missing, or being written right now
            await asyncio.sleep( 0.3 )
    return None

def takeFile( path, need_content=False ):
    # read and delete a flag file - None if there is none
    try:
        with open( path ) as f: text = f.read().strip()
    except FileNotFoundError:
        return None

    if need_content and not text: return None # writer not finished: look again next time

    with contextlib.suppress( FileNotFoundError ): os.remove( path )
    return text

def idleSince( st ):
    return time.monotonic() if BACKLIGHT and not st.play else None
# --------------------------------------------------------------------
async def elapsedLoop( st ):
    if not st.play: return

    width    = COLS - 5
    lag      = max( 0, round( ( time.time() * 1000 - st.timestamp ) / 1000 ) ) if st.timestamp else 0
    sec      = st.elapsed + lag
    time_mon = time.monotonic()
    while True:
        time_mon      += 1.0
        LCD.cursor_pos = ( ROWS - 1, 2 )
        LCD.write_string( ( second2hms( sec ) + st.total ).ljust( width )[ :width ] )
        sec           += 1
        sleep_time     = time_mon - time.monotonic() # keep 1s - no drift by running codes
        if sleep_time > 0: await asyncio.sleep( sleep_time )

async def main():
    loop = asyncio.get_running_loop()
    for sig in ( signal.SIGTERM, signal.SIGINT ):    # stop cleanly: LCD closed
        loop.add_signal_handler( sig, asyncio.current_task().cancel )

    st    = await loadStatus() or emptyState()
    draw( st )
    clock = asyncio.create_task( elapsedLoop( st ) )
    idle  = idleSince( st )
    try:
        while True:
            if takeFile( FILE_CHANGE ) is not None:
                clock.cancel()
                await asyncio.gather( clock, return_exceptions=True ) # wait until it has really stopped
                st    = await loadStatus() or st
                draw( st )
                clock = asyncio.create_task( elapsedLoop( st ) )
                idle  = idleSince( st )

            volume = takeFile( FILE_VOLUME, need_content=True )
            if volume:
                st.volume = volumeString( volume )
                if not st.logo:
                    LCD.cursor_pos = ( ROWS - 1, COLS - 3 )
                    LCD.write_string( st.volume )

            if idle is not None and time.monotonic() - idle >= BACKLIGHT_OFF_DELAY:
                LCD.backlight_enabled = False
                return

            await asyncio.sleep( 1 )
    finally:
        clock.cancel()
        LCD.close()

with contextlib.suppress( asyncio.CancelledError ):
    asyncio.run( main() )
    