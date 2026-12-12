<div id="gpiosvg" class="hide">
<?php include 'assets/img/gpio.svg';?>
<p class="gpiopin"><span></span>Off &ensp; <span class="on"></span> On / Active</p>
</div>
<?php
$onboardwlan = '/srv/http/data/shm/onboardwlan';
$greendot    = '&nbsp; <grn>&#9679;</grn> &nbsp; Each pin';
commonVariables( [
	  'buttons' => [ 'add',   'format',   'gear',    'microsd',   'networks', 'next', 'nvme',     'pause', 'play'
				   , 'power', 'previous', 'refresh', 'nfsserver', 'sata',     'stop', 'usbdrive', 'volume' ]
	, 'labels'  => [
		  'Airplay'       => 'airplay'
		, 'Bluetooth'     => 'bluetooth'
		, 'Device'        => ''
		, 'Output'        => ''
		, 'Power Button'  => 'power'
		, 'Renderers'     => ''
		, 'Server rAudio' => 'nfsserver'
		, 'Shared Data'   => 'networks'
		, 'Spectrum OLED' => 'mpd_oled'
		, 'Spotify'       => 'spotify'
		, 'Storage'       => ''
		, 'TFT 3.5" LCD'  => 'tft'
	]
	, 'menus'   => [
		  'refreshlibrary' => 'library'
		, 'relays'         => 'system'
	]
	, 'tabs'    => [ 'features', 'library', 'player' ]
] );
function hrefList( $list ) {
	$html      = '';
	foreach( $list as $l ) {
		$html.= '<a href="'.$l[ 2 ].'">'.$l[ 0 ].'</a> · '.$l[ 1 ].'<br>';
	}
	return $html;
}
// ----------------------------------------------------------------------------------
$head        = [
	  'title'  => 'System'
	, 'status' => 'system'
	, 'button' => 'power power'
	, 'help'   => $B->power.' Power'
];
$labels      = 'Version
	<br>Kernel
	<br>Firmware
	<br>Hardware
	<br>SoC
	<br>CPU';
$body        = [ htmlSectionStatus( 'system', $labels ) ];
htmlSection( $head, $body, 'system' );

$head        = [
	  'title'  => 'Status'
	, 'status' => 'status'
	, 'button' => 'refresh refresh'
	, 'help'   => $B->refresh.' Refresh every 10 seconds'
];
$labels      = 'CPU Load
	<br>Available Memory
	<br>Time
	<br>Up Time';
$help        = '<wh>CPU Load:</wh>
 · Average number of processes which are being executed and in waiting.
 · calculated over 1, 5 and 15 minutes.
 · Each one should not be constantly over 0.75 x CPU cores.';
$body        = [ htmlSectionStatus( 'status', $labels, '', $help ) ];
htmlSection( $head, $body, 'status' );
// ----------------------------------------------------------------------------------
$uid         = exec( 'id -u mpd' );
$gid         = exec( 'id -g mpd' );
$head        = [
	  'title'  => 'Storage'
	, 'status' => 'storage'
	, 'button' => 'add addnas'
	, 'list'   => true
	, 'help'   => <<< EOF
$B->add <a class="textdropdown">Add network or local storage</a>
<div class="drop hide">
<pre>
<g># backend commands</g>
mkdir -p "/mnt/MPD/NAS/<wh>NAME</wh>"

<g># SMB / CIFS: no user - username=guest, no password - password=""</g>
mount -t cifs "//<wh>SERVER_IP</wh>/<wh>SHARENAME</wh>" "/mnt/MPD/NAS/<wh>NAME</wh>" \
      -o username=<wh>USER</wh>,password=<wh>PASSWORD</wh>,uid=$uid,gid=$gid,iocharset=utf8

<g># NFS:</g>
mount -t nfs "<wh>SERVER_IP</wh>:<wh>/SHARE/PATH</wh>" "/mnt/MPD/NAS/<wh>NAME</wh>" \
      -o defaults,bg,soft,timeo=5
</pre>
</div>
 · $B->usbdrive USB: Mounted automatically.
 · $B->nvme$B->sata NVMe, SATA: To be mounted manually.
 · $B->nfsserver Server rAudio - All local storage moved to <c>/mnt</c>
 · <i class="i-server"></i> <i class="i-client"></i> Server / Client
 · Full path: <c>/mnt/MPD/...</c>

Note:
 · » <c>Name</c> - Reserved: <c>data</c> <c>NVME</c> <c>SATA</c> <c>SD</c> <c>USB</c>
 · Windows shares:
	· Use <c> SMB / CIFS </c> tab
	· Without password: <c>net user guest /active:yes</c> <g>(Windows console)</g>

$B->microsd$B->usbdrive$B->nvme$B->sata$B->networks Context menu
	· $B->format Format: <c>ext4</c> for unformatted / unpartitioned devices <g>(cannot be used on Windows)</g>
EOF
];
$body        = [ '<ul id="storage" class="entries"></ul>' ];
htmlSection( $head, $body, 'storage' );
// ----------------------------------------------------------------------------------
$head        = [ 'title'  => 'On-board Devices' ];
$body        = [
	[
		  'id'       => 'audio'
		, 'label'    => 'Audio'
		, 'sub'      => 'aplay'
		, 'status'   => true
		, 'disabled' => 'No other audio devices available.'
		, 'help'     => <<< EOF
 · For 3.5mm jack and HDMI audio output
 · Should not be disabled if there's no other DAC permanently installed.
EOF
	]
	, [
		  'id'       => 'bluetooth'
		, 'label'    => 'Bluetooth'
		, 'sub'      => 'bluetoothctl'
		, 'status'   => true
		, 'exist'    => $onboardwlan
		, 'disabled' => $L->bluetooth.' is currently connected.'
		, 'help'     => <<< EOF
$B->gear Discoverable to sender devices
EOF
	]
	, [
		  'id'       => 'wlan'
		, 'label'    => 'Wi-Fi'
		, 'sub'      => 'iw'
		, 'status'   => true
		, 'exist'    => $onboardwlan
		, 'disabled' => 'js'
		, 'help'     => <<< EOF
$B->gear Country of Wi-Fi regulatory domain:
	· <c>00</c> Least common denominator settings
		(Channels and transmit power permitted in all countries.)
	· Auto start Access Point - On failed connection or no router

Not applicable: Devices which have it hardcoded into EEPROM.
EOF
	]
];
htmlSection( $head, $body, 'onboard' );
// ----------------------------------------------------------------------------------
$helpi2s     = <<< EOF
I²S DAC/audio HAT(Hardware Attached on Top) for audio output.
 · I²S devices with EEPROM might be automatically detected.
 · See  if it's already set: $T->player$L->device
$B->gear Option to disable I²S EEPROM read
		(for I²S devices with obsolete EEPROM)
EOF;
$head        = [ 'title' => 'GPIO Devices' ];
$body        = [
	  [
		  'id'       => 'i2s'
		, 'label'    => 'Audio - I²S'
		, 'sub'      => 'dtoverlay'
		, 'help'     => $helpi2s
	]
	, [
		  'id'       => 'i2smodule'
		, 'label'    => 'Audio - I²S'
		, 'sub'      => 'dtoverlay'
		, 'input'    => '<select id="i2smodule"></select>'
		, 'help'     => $helpi2s
	]
	, [
		  'id'       => 'powerbutton'
		, 'label'    => 'Power Button'
		, 'sub'      => 'libgpiod'
		, 'disabled' => $L->spectrumoled.$isenabled
		, 'help'     => <<< EOF
<a class="img" data-name="powerbutton">Power button and LED</a> - power on/off rAudio
$B->gear
	· On - Fixed to pin <c>5</c>
	· Off - Default: pin <c>5</c> (single pin on+off)
EOF
	]
	, [
		  'id'       => 'relays'
		, 'label'    => 'Relay Module'
		, 'sub'      => 'libgpiod'
		, 'help'     => <<< EOF
<a class="img" data-name="relays">Relay module</a> - power on/off peripheral equipments
 · Module with jumper <c>High/Low Level Trigger</c> (set to <c>High</c>)
 · Can be enabled and run as a test without a connected relay module.
 · More info: <a href="https://github.com/rern/R_GPIO/blob/master/README.md">+R GPIO</a>
On/Off: $M->relays
Toggle test: $B->gear
	<tab>Pin - Name</tab> $greendot
	<tab>Sequence</tab> $B->power All
EOF
	],
	[
		  'id'       => 'rotaryencoder'
		, 'label'    => 'Rotary Encoder'
		, 'sub'      => 'rotaryencoder'
		, 'status'   => true
		, 'help'     => <<< EOF
<a class="img" data-name="rotaryencoder">Rotary encoder</a> for:
 · $B->volume Turn
 · $B->play$B->pause$B->stop Push
 · $B->previous Double click
 · $B->next Long press
EOF
	]
	, [
		  'id'       => 'vuled'
		, 'label'    => 'VU LED'
		, 'sub'      => 'cava'
		, 'status'   => true
		, 'help'     => <<< EOF
<a class="img" data-name="vuled">LEDs</a> - display audio level (<bl id="ledcalc">LED resister calculator</bl>)
Toggle test: $B->gear
	$greendot
	$B->power All
EOF
	]
];
htmlSection( $head, $body, 'gpio' );
// ----------------------------------------------------------------------------------
$head        = [ 'title' => 'Displays' ];
$body        = [
	  [
		  'id'       => 'lcdchar'
		, 'label'    => 'Character LCD'
		, 'sub'      => 'lcdchar'
		, 'status'   => true
		, 'help'     => <<< EOF
<a class="img" data-name="lcdchar">LCD module</a> - display playback data on 16x2 / 20x4 LCD modules.
EOF
	]
	, [
		  'id'       => 'monitor'
		, 'label'    => 'Monitor'
		, 'sub'      => 'non-HDMI'
		, 'exist'    => '/bin/firefox'
		, 'help'     => <<< EOF
Only for:
 · <a class="img" data-name="lcd">TFT LCD module</a> with resistive touchscreen
 · Raspberry Pi Touch Display 2

Note: HDMI connected displays need no settings.
EOF
	]
	,[
		  'id'       => 'mpd_oled'
		, 'label'    => 'Spectrum OLED'
		, 'sub'      => 'mpd_oled'
		, 'status'   => true
		, 'disabled' => $L->powerbutton.$isenabled
		, 'help'     => <<<EOF
<a class="img" data-name="mpd_oled">OLED module</a> - display audio level spectrum

Note: Not yet support $L->airplay $L->spotify
EOF
	]
];
htmlSection( $head, $body, 'display' );
// ----------------------------------------------------------------------------------
$head        = [ 'title' => 'Environment' ];
$body        = [
	[
		  'id'       => 'hostname'
		, 'label'    => 'Player Name'
		, 'sub'      => 'hostnamectl'
		, 'status'   => true
		, 'input'    => '<input type="text" id="hostname" readonly>'
		, 'help'     => <<< EOF
For:
 · Access point, AirPlay, Bluetooth, SnapCast, Spotify, UPnP
 · Web Interface URL: <c id="avahiurl"></c>
 · System hostname
EOF
	]
	, [
		  'id'       => 'timezone'
		, 'label'    => 'Time Zone'
		, 'sub'      => 'timedatectl'
		, 'status'   => true
		, 'input'    => 'timezone'
		, 'help'     => <<< EOF
$B->gear Servers for time sync and package mirror
EOF
	]
	, [
		  'id'       => 'soundprofile'
		, 'label'    => 'Sound Profile'
		, 'help'     => <<< EOF
Tweak kernel parameters to improve sound quality.
$B->gear Properties:
	 · Swapiness (default: <c>60</c>)
		· Balance between swap disk vs system memory cache
		· Low - less swap
	 · Maximum Transmission Unit (default: <c>1500</c> bytes)
		· Maximum size of one packet that can be transmitted
		· High - less overhead more efficiency
		· Low - less delay
	 · Transmit Queue Length (default: <c>1000</c>)
		· Number of packets allowed per kernel transmit queue
		· High - improve performance under high load
EOF
	]
	, [
		  'id'       => 'templimit'
		, 'sub'      => 'temp_soft_limit'
		, 'label'    => "User's Soft Limit"
		, 'help'     => <<<EOF
Custom temperature limit for CPU speed to throttle from 1400MHz to 1200MHz.

Note:
 · Default: 60°C
 · Can be raised to a maximum of 70, but may cause instability.
 · RPi 3A+ and 3B+ only
EOF
	]
];
htmlSection( $head, $body, 'environment' );
// ----------------------------------------------------------------------------------
$head        = [ 'title' => 'Data and Settings' ];
$body        = [
	[
		  'id'       => 'backup'
		, 'label'    => 'Backup'
		, 'help'     => <<< EOF
Backup all data and settings:
 · Library: Database, Bookmarks, DAB Radio, Web Radio
 · Playback: Lyrics
 · Playlist: Audio CD, Saved playlists
 · Settings
EOF
	]
	, [
		  'id'       => 'restore'
		, 'label'    => 'Restore'
		, 'help'     => <<< EOF
 · Restore all data and settings from a backup file.
 · Reset to default - Reset everything except Wi-Fi connection and custom LAN
EOF
	]
	, [
		  'id'       => 'shareddata'
		, 'label'    => 'Shared Data'
		, 'disabled' => $L->serverraudio.$isenabled
		, 'help'     => <<< EOF
Connect shared data as client for:
 · Library database
 · Data: Audio CD, bookmarks, lyrics, saved playlists and Web Radio
 · Display: Items, options and order of Library home

• <wh>rAudio as server:</wh> (Alternative 1)
	Server:  $T->features$L->serverraudio
		· Permissions: <c>777</c>
	Clients: $L->shareddata <tab><i class="i-nfsserver"></i> rAudio</tab>

• <wh>Other servers:</wh> (Alternative 2)
	Server: Create 2 shares: <gr>(any names)</gr>
		· <c>SOURCE</c> for music files
		· <c>DATABASE</c> for database and settings
		· Permissions: <gr>Full Control</gr>
			· Linux:
				NFS » <c>rw</c>
				CIFS/SMB » <c>read only = no</c>
			· Windows:
				<tab>Sharing</tab>
					<btn>Advanced Sharing...</btn> ■ Share this folder
					<btn>Permissions</btn> » Everyone ■ Full Control
				<tab>Security</tab>
					<btn>Edit...</btn> » Everyone ■ Full Control
	Clients:
		· 1st client:
			$L->storage $B->add » <c>SOURCE</c>
			$M->refreshlibrary Update database
			$L->shareddata » <c>DATABASE</c>
			<gr>(Local data will be transfered to <c>DATABASE</c>)</gr>
		· Other clients:
			$L->shareddata » <c>DATABASE</c>
			<gr>(<c>SOURCE</c> will be arranged accordingly.)</gr>

Note:
 · Enabled: $B->microsd SD and $B->usbdrive USB - Hidden

EOF
	]
];
htmlSection( $head, $body, 'datasetting' );
// ----------------------------------------------------------------------------------
$listui      = [
	[
	    'nginx'
	  , 'HTTP and reverse proxy, a mail proxy, and a generic TCP/UDP proxy server'
	  , 'https://nginx.org/en/'
	],[
	    'PHP'
	  , 'PHP: Hypertext Preprocessor - A scripting language for web server side'
	  , 'https://www.php.net'
	],[
	    'CSS'
	  , 'Cascading Style Sheets for describing the presentation of HTMLs'
	  , 'https://www.w3.org/TR/CSS'
	],[
	    'HTML'
	  , 'Hypertext Markup Language for displaying documents in web browsers'
	  , 'https://whatwg.org'
	],[
	    'JavaScript'
	  , 'A scripting language for working with HTML Document Object Model'
	  , 'https://developer.mozilla.org/en-US/docs/Web/JavaScript'
	]
];
$listplugin  = [
	[
	    'jQuery'
	  , 'A JavaScript library for simplifying HTML DOM tree traversal and manipulation'
	  , 'https://jquery.com/'
	],[
	    'MphpD'
	  , 'A fully-featured, dependency-free PHP library for MPD'
	  , 'https://codeberg.org/FloFaber/MphpD'
	],[
	    'pica'
	  , 'Resize image in browser'
	  , 'https://github.com/nodeca/pica'
	],[
	    'Plotly'
	  , 'Graphing Library <gr>(for Camilla DSP)</gr>'
	  , 'https://plotly.com/javascript/'
	],[
	    'qr.js'
	  , 'QR code generator'
	  , 'https://github.com/lifthrasiir/qr.js'
	],[
	    'Lato'
	  , 'Main font'
	  , 'http://www.latofonts.com/lato-free-fonts'
	],[
	    'Inconsolata'
	  , 'Monospace font'
	  , 'https://fonts.google.com/specimen/Inconsolata'
	]
];
$indexhtml   = '';
for( $i = 'A'; $i !== 'AA'; $i++ ) $indexhtml.= '<a>'.$i.'</a>';
?>
<div id="divabout" class="section">
	<a id="logo" href="https://github.com/rern/rAudio" target="_blank">
		<img src="/assets/img/icon.svg"><span id="logo-r">rAudio</span>
		<br>
		<img src="/assets/img/qrgithub.png"><span id="logo-b">by rern</span>
	</a>

	<heading class="subhead">Back End</heading>
	<div class="list">
		<a href="https://www.archlinuxarm.org">Arch Linux Arm</a> · Arch Linux for ARM processors
	</div>
	<div class="listtitle backend">Packages: <?=$indexhtml?></div>
	<div class="list"></div>

	<heading class="subhead">Front End</heading>
	<div class="list"><?=hrefList( $listui )?></div>
	<div class="listtitle plugins">Plugins:</div>
	<div class="list hide"><?=hrefList( $listplugin )?></div>

	<heading class="subhead">Data</heading>
	<div class="list">
		<a href="https://last.fm">last.fm</a> · Coverarts and artist biographies<br>
		<a href="https://coverartarchive.org">Cover Art Archive</a> · Coverarts - secondary<br>
		<a href="https://webservice.fanart.tv">fanart.tv</a> · Artist images<br>
		<a href="https://radioparadise.com">Radio Paradise</a>, <a href="https://fip.fr/">Fip</a>, <a href="https://francemusique.fr/">France Musique</a> · Coverarts for their own stations<br>
		<a href="http://gnudb.gnudb.org">GnuDB</a> · Audio CD track list<br>
	</div>
</div>

<?php
htmlMenu( [ 'info', 'forget', 'mount', 'sleep', 'unmount', 'format' ] );
