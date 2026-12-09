#!/bin/python

# rAudio character LCD
#   lcdchar.py                  playback status daemon (runs until stopped)
#
# Trigger changes via FIFO (/tmp/lcdchar.fifo):
#   echo status > FIFO          reload status.json
#   echo volume N > FIFO        update volume (0-100)
#   echo off > FIFO             backlight off
#   echo logo > FIFO            show rAudio logo
#   echo clear > FIFO           clear display
#   echo "some text" > FIFO     clear display and show text on the last row

import asyncio
import contextlib
import json
import os
import signal
import stat
import textwrap
import time
import unicodedata
from pathlib import Path
from types import SimpleNamespace

FILE_CONF   = '/srv/http/data/system/lcdchar.json'
FILE_STATUS = '/srv/http/data/shm/status.json'
FIFO        = '/tmp/lcdchar.fifo'

BACKLIGHT_OFF_DELAY = 60          # seconds not playing before backlight off

with open( FILE_CONF ) as f: CONF = json.load( f )

INF       = CONF[ 'INF' ]         # i2c | gpio
COLS      = CONF[ 'COLS' ]
CHARMAP   = CONF[ 'CHARMAP' ]
BACKLIGHT = CONF.get( 'BACKLIGHT' )   # True: turn off backlight when not playing
ROWS      = 2 if COLS < 20 else 4
cmA00     = CHARMAP == 'A00'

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
LOGO   = ( ' \r\n' if ROWS > 2 else '' ) + SPACES + RA + RN + SPACES + 'rAudio'

LOGO_LINES  = ( [ '' ] if ROWS > 2 else [] ) + [ SPACES + RA, SPACES + 'rAudio' ]
LOGO_LINES += [ '' ] * ( ROWS - len( LOGO_LINES ) ) # same layout as LOGO, one string per row

ASCII_MAP = str.maketrans( {
      '\r': ' ', '\n': ' ', '\t': ' '
    , '‘': "'",  '’': "'",  '‚': "'"
    , '“': '"',  '”': '"',  '„': '"'
    , '–': '-',  '—': '-',  '−': '-'
    , '…': '...'
} )

# --------------------------------------------------------------------

def clean( text ):
    # sanitize control/typographic chars; A00 charmap has no accented letters: drop accents
    text = str( text or '' ).translate( ASCII_MAP )
    if cmA00:
        text = ''.join( c for c in unicodedata.normalize( 'NFD', text )
                        if unicodedata.category( c ) != 'Mn' )
    return text

def clip( text ):
    return clean( text )[ :COLS ]

def wrapPages( text ):
    # split text into word-wrapped COLS-wide pages; pad 1 leading space on page 1+
    if not text or len( text ) <= COLS:
        return [ ( text or '' ).ljust( COLS )[ :COLS ] ]
    chunks = textwrap.wrap( text, width=COLS, subsequent_indent=' ', break_long_words=True, break_on_hyphens=False )
    return [ c.ljust( COLS )[ :COLS ] for c in chunks ] or [ ' ' * COLS ]

def flag( v ):
    return str( v ).lower() in ( 'true', '1' )

def num( v ):
    # seconds may arrive as 12.4 or "12.4" or null
    try:    return round( float( v ) )
    except ( TypeError, ValueError ): return 0

def second2hms( sec ):
    h, r = divmod( max( 0, int( sec ) ), 3600 )
    m, s = divmod( r, 60 )
    if h: return f"{h}:{m:02d}:{s:02d}"
    if m: return f"{m}:{s:02d}"
    return f"{s}"

def volumeString( v ):
    # always 3 characters, right aligned - and never a newline from the file
    return '   ' if v in ( None, False, '' ) else str( v ).strip().rjust( 3 )[ -3: ]

# --------------------------------------------------------------------

def emptyState():
    pages = [ [ ' ' * COLS ] for _ in range( ROWS - 1 ) ]
    return SimpleNamespace( play=False, state='stop', pages=pages, num_pages=1
                          , shown=[ None ] * ( ROWS - 1 ), progress='', total=''
                          , elapsed=0, duration=0, volume='   ', logo=False )

def readStatus():
    with open( FILE_STATUS ) as f: s = json.load( f )
    g       = s.get
    if g( 'pllength' ) is not None and num( g( 'pllength' ) ) == 0: # empty playlist: logo
        pages = [ wrapPages( t ) for t in LOGO_LINES ]
        return SimpleNamespace( play=False, state='stop', pages=pages, num_pages=1
                              , shown=[ None ] * len( pages ), progress='', total=''
                              , elapsed=0, duration=0, volume=volumeString( g( 'volume' ) ), logo=True )

    state   = g( 'state' ) or 'stop'
    play    = flag( s[ 'play' ] ) if 'play' in s else state == 'play'
    file    = g( 'file' )    or ''
    station = g( 'station' ) or ''
    Artist  = g( 'Artist' )  or ''
    Title   = g( 'Title' )   or ''
    Album   = g( 'Album' )   or ''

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

    Artist, Title, Album = [ clean( v ).strip() or DOTS for v in ( Artist, Title, Album ) ]
    if ROWS == 2:
        lines = [ Title if state != 'stop' else '' ]
    else:
        lines = [ Artist, Title, Album ]

    pages     = [ wrapPages( t ) for t in lines ]
    num_pages = max( ( len( p ) for p in pages ), default=1 )

    Time      = num( g( 'Time' ) )
    timestamp = num( g( 'timestamp' ) )
    lag       = max( 0, round( ( time.time() * 1000 - timestamp ) / 1000 ) ) if play and timestamp else 0
    elapsed   = num( g( 'elapsed' ) ) + lag
    if Time and elapsed > Time:
        elapsed = Time

    slash = ( ' / ' if COLS > 16 else '/' ) if Time else ''
    total = second2hms( Time ) if Time else ''
    if state == 'stop':
        progress = total
        total    = ''
    else:
        total    = slash + total
        progress = second2hms( elapsed ) + total if elapsed else ''

    return SimpleNamespace(
          play      = play
        , state     = state
        , pages     = pages
        , num_pages = num_pages
        , shown     = [ None ] * len( pages )
        , progress  = progress
        , total     = total               # shown after the running clock
        , elapsed   = elapsed
        , duration  = Time
        , volume    = volumeString( g( 'volume' ) )
        , logo      = False
    )

def drawLines( st, page=0 ):
    for row, row_pages in enumerate( st.pages ):
        line = row_pages[ page ] if page < len( row_pages ) else ' ' * COLS
        if st.shown[ row ] != line:
            LCD.cursor_pos  = ( row, 0 )
            LCD.write_string( line )
            st.shown[ row ] = line

def draw( st ):
    st.shown = [ None ] * len( st.pages )
    drawLines( st, 0 )
    if st.logo: return

    width          = COLS - 5
    LCD.cursor_pos = ( ROWS - 1, 0 )
    LCD.write_string( ICON.get( st.state, ICON[ 'stop' ] ) + st.progress.ljust( width )[ :width ] + st.volume.ljust( 3 ) )

def drawLogo():
    LCD.write_string( LOGO )

async def loadStatus():
    for _ in range( 3 ):
        try:
            return readStatus()
        except ( OSError, ValueError ): # missing, or being written right now
            await asyncio.sleep( 0.3 )
    return None

def openFifo():
    if os.path.exists( FIFO ) and not stat.S_ISFIFO( os.stat( FIFO ).st_mode ):
        os.remove( FIFO )                   # a plain file: a writer ran while the service was down
    if not os.path.exists( FIFO ):
        os.makedirs( os.path.dirname( FIFO ), exist_ok=True )
        os.mkfifo( FIFO )
    os.chmod( FIFO, 0o666 )                 # umask would hide this; writers may run as another user
    return os.open( FIFO, os.O_RDWR | os.O_NONBLOCK ) # O_RDWR: no end-of-file when a writer closes

def idleSince( st ):
    return time.monotonic() if BACKLIGHT and not st.play else None

# --------------------------------------------------------------------

async def elapsedLoop( st ):
    if st.logo: return
    pages = st.num_pages
    if not st.play and pages <= 1: return

    width    = COLS - 5
    sec      = st.elapsed
    time_mon = time.monotonic()
    page     = 0
    pause    = True # pause 1 sleep between each scroll

    while True:
        time_mon  += 1.0
        sleep_time = time_mon - time.monotonic() # keep 1s - no drift by running codes
        if sleep_time > 0: await asyncio.sleep( sleep_time )
        else:              time_mon = time.monotonic()

        if st.play:
            sec += 1
            if st.duration and sec > st.duration:
                sec = st.duration
            text = second2hms( sec ) + st.total if sec else ''
            LCD.cursor_pos = ( ROWS - 1, 2 )
            LCD.write_string( text.ljust( width )[ :width ] )

        if pages > 1:
            if pause:
                pause = False
            else:
                page  = ( page + 1 ) % pages
                drawLines( st, page )
                pause = True

async def stopClock( clock ):
    if clock:
        clock.cancel()
        await asyncio.gather( clock, return_exceptions=True )
    return None

async def main():
    loop = asyncio.get_running_loop()
    task = asyncio.current_task()
    for sig in ( signal.SIGTERM, signal.SIGINT ):    # stop cleanly: LCD closed
        loop.add_signal_handler( sig, task.cancel )

    fd    = openFifo()
    queue = asyncio.Queue()
    buf   = b''

    def onReadable(): # called by the event loop as soon as a writer sends something
        nonlocal buf
        try:    buf += os.read( fd, 4096 )
        except BlockingIOError: return

        *lines, buf = buf.split( b'\n' )
        buf         = buf[ -4096: ]                  # no newline for a long time: junk
        for line in lines: queue.put_nowait( line.decode( errors='replace' ).strip() )

    loop.add_reader( fd, onReadable )
    clock = None

    try:
        st = await loadStatus() or emptyState()
        LCD.backlight_enabled = True
        if st.play:
            draw( st )
            clock = asyncio.create_task( elapsedLoop( st ) )
        else:
            LCD.clear()
            drawLogo()
            st.logo = True
        idle = idleSince( st )

        while True:
            timeout = None if idle is None else max( 0, idle + BACKLIGHT_OFF_DELAY - time.monotonic() )
            try:
                cmds = [ await asyncio.wait_for( queue.get(), timeout ) ]
            except asyncio.TimeoutError:
                clock = await stopClock( clock )     # no scroll on timeout sleep
                LCD.backlight_enabled = False
                idle = None                          # backlight is off; wait indefinitely for next FIFO cmd
                continue

            while not queue.empty(): cmds.append( queue.get_nowait() ) # a burst: handle at once

            action, text, volume = None, None, None
            for cmd in cmds:                         # in order: latest command wins
                if not cmd: continue
                name, _, arg = cmd.partition( ' ' )
                arg = arg.strip()
                if name == 'status':
                    action, text, volume = 'status', None, None
                elif name == 'volume' and arg:
                    volume = arg
                elif cmd in ( 'off', 'logo', 'clear' ):
                    action, text, volume = cmd, None, None
                elif name == 'text':
                    action, text, volume = 'text', arg, None
                else:
                    action, text, volume = 'text', cmd, None

            if action == 'off':
                clock = await stopClock( clock )
                LCD.backlight_enabled = False
                idle = None
                continue

            if action in ( 'logo', 'clear', 'text' ):
                clock = await stopClock( clock )
                st.play = False
                st.logo = True                       # suppress volume writes while static screen is shown
                LCD.backlight_enabled = True
                LCD.clear()
                if action == 'logo':
                    drawLogo()
                elif action == 'text':
                    LCD.cursor_pos = ( ROWS - 1, 0 )
                    LCD.write_string( clip( text ) )
                idle = idleSince( st )
                continue

            if action == 'status':
                clock = await stopClock( clock )
                st = await loadStatus() or st
            if volume:
                st.volume = volumeString( volume )

            if action == 'status':
                LCD.backlight_enabled = True
                draw( st )
                clock = asyncio.create_task( elapsedLoop( st ) )
                idle  = idleSince( st )
            elif volume and not st.logo:
                LCD.backlight_enabled = True
                LCD.cursor_pos = ( ROWS - 1, COLS - 3 )
                LCD.write_string( st.volume )
                idle = idleSince( st )
                if clock is None:
                    clock = asyncio.create_task( elapsedLoop( st ) )

    finally:
        if clock: clock.cancel()
        loop.remove_reader( fd )
        os.close( fd )
        with contextlib.suppress( OSError ): os.remove( FIFO )
        try:
            LCD.backlight_enabled = True
            LCD.clear()
            drawLogo()
        except Exception:
            pass
        LCD.close()

with contextlib.suppress( asyncio.CancelledError ):
    asyncio.run( main() )
