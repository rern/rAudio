W.reboot          = data => {
	BANNER( data.id, $( '#div'+ data.id +' .col-l .label' ).text(), 'Reboot required', 5000 );
}
W.storage         = data => {
	if ( 'formatting' in data ) {
		S.formatting   = data.formatting;
		$( '#storage li' )
			.filter( '[ data-id="'+ S.formatting +'"]' )
			.find( 'i' )
			.addClass( 'blink' );
	} else {
		S.formatting   = false;
		S.list.storage = data.storage;
		UTIL.renderStorage();
		COMMON.statusToggle( 'refresh' );
		if ( ! $( '#codestorage' ).hasClass( 'hide' ) ) STATUS( 'storage' );
	}
}

var CONFIG        = {
	  _disable      : {
		  shareddata : () => {
			INFO( {
				  ...SW
				, message : 'Disable and restore local data?'
				, cancel  : SWITCH.cancel
				, okcolor : V.orange
				, ok      : () => {
					NOTIFY_COMMON( 'Disable ...' );
					BASH( [ 'shareddatadisable', 'OFF' ] );
				}
			} );
		}
	}
	, _prompt       : {
		  backup  : () => {
			var d     = new Date();
			var month = '0'+ ( d.getMonth() + 1 );
			var date  = '0'+ d.getDate();
			var ymd   = d.getFullYear() + month.slice( -2 ) + date.slice( -2 );
			INFO( {
				  ...SW
				, message : 'Save all data and settings'
				, list    : [ 'Filename', 'text', { suffix: '.gz' } ]
				, values  : 'rAudio_backup-'+ ymd
				, cancel  : SWITCH.cancel
				, ok      : () => {
					NOTIFY_COMMON( 'Process ...' );
					BASH( 'system-databackup.sh', data => {
						if ( data == 1 ) {
							NOTIFY_COMMON( 'Download ...' );
							fetch( '/data/shm/backup.gz' )
								.then( response => response.blob() )
								.then( blob => {
									var url = window.URL.createObjectURL( blob );
									var a = document.createElement( 'a' );
									a.style.display = 'none';
									a.href = url;
									a.download = _INFO.val() +'.gz';
									document.body.appendChild( a );
									a.click();
									setTimeout( () => {
										a.remove();
										window.URL.revokeObjectURL( url );
										BANNER_HIDE();
									}, 1000 );
								} ).catch( () => {
									_INFO.warning( SW.icon, SW.title, 'File download failed.' );
								} );
						} else {
							INFO( {
								  ...SW
								, message : 'Backup failed.'
							} );
							BANNER_HIDE();
						}
					} );
				}
			} );
		}
		, i2s     : () => UTIL.option.i2smodule()
		, restore : () => {
			INFO( {
				  ...SW
				, tablabel : [ 'From Backup', 'Reset To Default' ]
				, tab      : [ '', UTIL.restoreReset ]
				, list     : [ 'Library database only', 'checkbox' ]
				, file     : { oklabel: ICON( 'restore' ) +'Restore', type : '.gz' }
				, cancel   : SWITCH.cancel
				, oklabel  : ICON( 'restore' ) +'Restore'
				, okcolor  : V.orange
				, ok       : () => {
					NOTIFY_COMMON( 'Restore ...' );
					var formdata = new FormData();
					formdata.append( 'cmd', 'datarestore' );
					formdata.append( 'file', I.infofile );
					formdata.append( 'libraryonly', _INFO.val() );
					fetch( 'cmd.php', { method: 'POST', body: formdata } )
						.then( response => response.text() )
						.then( message => {
							COMMON.loaderHide();
							if ( message ) _INFO.warning(  SW.icon,  SW.title, message );
						} );
					COMMON.loader();
				}
			} );
		}
		, shareddata    : () => UTIL.mount.mount()
	}
	, bluetooth     : values => BLUETOOTH( values )
	, i2smodule     : () => {
		if ( S.audioaplayname === 'cirrus-wm5102' ) {
			UTIL.wm5102();
		} else {
			SETTING( 'i2smodule', values => {
				INFO( {
					  ...SW
					, list         : [ 'Disable EEPROM read', 'checkbox' ]
					, values       : values
					, checkchanged : true
					, ok           : () => BASH( [ 'i2seeprom', _INFO.val() ] )
				} );
			} );
		}
	}
	, lcdchar       : data => {
		UTIL.lcdchar[ data.values.INF ]( data );
	}
	, monitor       : values => {
		UTIL.monitor[ values.MODEL === 'rpidisplay2' ? 'rpidisplay2' : 'tft' ]( values );
	}
	, mpd_oled      : values => {
		var chip       = {
			  'SH1106 I²C'  : 6
			, 'SH1106 SPI'  : 7
			, 'SSD130x I²C' : 3
			, 'SSD130x SPI' : 1
			, 'Seeed I²C'   : 4
		}
		INFO( {
			  ...SW
			, list         : [
				  [ 'Controller',              'select', chip ]
				, [ 'Refresh <gr>(baud)</gr>', 'select', { kv: { '800,000': 800000, '1,000,000': 1000000, '1,200,000': 1200000 } } ]
				, [ 'Spectrum only',           'checkbox' ]
			]
			, values       : values
			, checkchanged : S.mpd_oled
			, boxwidth     : 140
			, beforeshow   : () => {
				var $baud = $( '#infoList tr' ).eq( 1 );
				$baud.toggleClass( 'hide', S.mpd_oled && ( values.CHIP < 3 || values.CHIP > 6 ) );
				$( '#infoList select' ).eq( 0 ).on( 'input', function() {
					var val = this.value;
					$baud.toggleClass( 'hide', val < 3 || val > 6 );
				} );
			}
			, cancel       : SWITCH.cancel
			, ok           : SWITCH.enable
		} );
	}
	, powerbutton   : values => {
		values === true ? UTIL.powerbutton.ap() : UTIL.powerbutton.sw( values );
	}
	, relays        : data => {
		S.relays ? UTIL.relays.order( data ) : UTIL.relays.name( data );
	}
	, rotaryencoder : values => {
		INFO( {
			  ...SW
			, message      : UTIL.gpiosvg
			, list         : [
				  [ ICON( 'tag gr' ), ICON( 'gpiopins gr' ) +'Pin' ]
				, [ 'CLK',  ...select_pins ]
				, [ 'DT',   ...select_pins ]
				, [ 'SW',   ...select_pins ]
				, [ 'Step', 'radio',  { '1%': 1, '2%': 2 } ]
			]
			, boxwidth     : 70
			, values       : values
			, checkchanged : S.rotaryencoder
			, cancel       : SWITCH.cancel
			, ok           : SWITCH.enable
			, fileconf     : true
		} );
	}
	, soundprofile  : values => {
		INFO( {
			  ...SW
			, list         : [
				  [ 'Swappiness',            'number' ]
				, [ 'Max Transmission Unit', 'number', { suffix: 'byte' } ]
				, [ 'Transmit Queue Length', 'number' ]
			]
			, boxwidth     : 70
			, values       : values
			, checkchanged : true
			, checkblank   : true
			, cancel       : SWITCH.cancel
			, ok           : SWITCH.enable
			, fileconf     : true
		} );
	}
	, templimit     : values => {
		INFO( {
			  ...SW
			, list         : [ 'Throttle at <gr>(°C)</gr>', 'number', { updn: { step: 1, min: 60, max: 70 } } ]
			, footer       : '(default: 60)'
			, boxwidth     : 70
			, values       : values
			, checkchanged : S.templimit || ! S.templimit && values.DEGREE === 60
			, cancel       : SWITCH.cancel
			, ok           : SWITCH.enable
		} );
	}
	, timezone      : () => UTIL.server.ntp()
	, vuled         : values => {
		var list   = [ [ ICON( 'vuled gr' ), ICON( 'gpiopins gr' ) +'Pin' ] ];
		var prefix = '<gr>#</gr> ';
		values.forEach( ( p, i ) => list.push(  [ prefix + ( i + 1 ), ...select_pins ] ) );
		INFO( {
			  ...SW
			, message      : UTIL.gpiosvg
			, list         : list
			, footer       : ICON( 'power' ) +'On/Off'
			, values       : values
			, checkchanged : S.vuled
			, checkunique  : true
			, boxwidth     : 70
			, beforeshow   : () => {
				_INFO.addRemove( () => {
					var infoval = _INFO.val( 'array' );
					$( '#infoList tr' ).each( ( i, el ) => {
						if ( i ) $( el ).find( 'td' ).eq( 0 ).html( prefix + i );
						$( '#infoList .i-remove' ).toggleClass( 'disabled', $( '#infoList select' ).length < 2 );
					} );
				} );
			}
			, cancel       : SWITCH.cancel
			, ok           : () => {
				NOTIFY_COMMON();
				BASH( [ 'vuled', _INFO.val().join( ' ' ), 'CMD PINS' ] );
			}
		} );
	}
	, wlan          : data => {
		INFO( {
			  ...SW
			, list         : [
				  [ 'Country',                 'select', data.list ]
				, [ 'Auto start Access Point', 'checkbox' ]
			]
			, footer       : '<gr>(if not connected)</gr>'
			, boxwidth     : 250
			, values       : data.values
			, checkchanged : S.wlan
			, beforeshow   : () => $( '.infofooter' ).css( 'margin-top', '-16px' )
			, cancel       : SWITCH.cancel
			, ok           : SWITCH.enable
		} );
	}
}
var UTIL          = {
	  board2bcm     : {
		   7:4,   8:14, 10:15, 11:17, 12:18, 13:27, 15:22, 16:23, 18:24, 19:10, 21:9,  22:25
		, 23:11, 24:8,  26:7,  29:5,  31:6,  32:12, 33:13, 35:19, 36:16, 37:26, 38:20, 40:21
	}
	, monitor       : {
		  json        : {
			  icon       : 'monitor'
			, title      : 'Monitor'
			, tablabel     : [ 'TFT 3.5" LCD', 'RPi Touch 2' ]
		}
		, tft         : values => {
			var type = {
				  'Generic'               : 'tft35a'
				, 'Waveshare (A)'         : 'waveshare35a'
				, 'Waveshare (B)'         : 'waveshare35b'
				, 'Waveshare (B) Rev 2.0' : 'waveshare35b-v2'
				, 'Waveshare (C)'         : 'waveshare35c'
			}
			var enabled = S.monitor && S.monitormodel !== 'rpidisplay2';
			INFO( {
				  ...UTIL.monitor.json
				, tab          : [ '', UTIL.monitor.rpidisplay2 ]
				, list         : [ 'Type', 'select', type ]
				, footer       : '<span>'+ ICON( 'cursor' ) +'Calibrate</span>'
				, values       : values
				, checkchanged : enabled
				, boxwidth     : 190
				, beforeshow   : () => {
					$( '.infofooter span' )
						.toggleClass( 'disabled', ! enabled )
						.on( 'click', function() {
							NOTIFY( SW.icon, 'Calibrate Touchscreen', 'Start ...' );
							BASH( [ 'tftcalibrate' ] );
					} );
				}
				, cancel       : SWITCH.cancel
				, ok           : SWITCH.enable
			} );
		}
		, rpidisplay2 : values => {
			INFO( {
				  ...UTIL.monitor.json
				, tab          : [ () => UTIL.monitor.tft(), '' ]
				, list         : [ 'Raspberry Pi Touch Display 2', 'checkbox' ]
				, values       : true
				, checkchanged : S.monitor && S.monitormodel === 'rpidisplay2'
				, cancel       : SWITCH.cancel
				, ok           : () => BASH( [ 'monitor', 'rpidisplay2', _INFO.val(), 'CMD MODEL ON' ] )
			} );
		}
	}
	, gpiosvg       : $( '#gpiosvg' ).html()
	, hostname      : () => {
		SW = {
			  id    : 'hostname'
			, icon  : 'hostname'
			, title : 'Player Name'
		}
		INFO( {
			  ...SW
			, list         : [ 'Name', 'text' ]
			, values       : { NAME: S.hostname }
			, checkblank   : true
			, checkchanged : true
			, beforeshow   : () => {
				$( '#infoList input' ).on( 'input', function() {
					$( this ).val( $( this ).val().replace( /[^a-zA-Z0-9-]+/g, '' ) );
				} );
			}
			, ok           : () => {
				SWITCH.enable();
				$( '#hostname' ).addClass( 'disabled' );
			}
		} );
	}
	, i2smodule     : {
		  hide     : () => {
			$( '#i2s' )
				.removeClass( 'disabled' )
				.prop( 'checked', false );
			$( '#divi2s' ).removeClass( 'hide' );
			$( '#divi2smodule' ).addClass( 'hide' );
		}
		, selected : () => {
			$( '#i2smodule option' ).each( ( i, el ) => { // for 1 value : multiple names
				var $this = $( el );
				if ( $this.text() === S.audiooutput && $this.val() === S.audioaplayname ) {
					$this.prop( 'selected', true );
					return false
				}
			} );
		}
		, show     : () => {
			$( '#divi2s' ).addClass( 'hide' );
			$( '#divi2smodule' ).removeClass( 'hide' );
			$( '#setting-i2smodule' ).toggleClass( 'hide', ! S.i2smodule );
		}
	}
	, lcdchar       : {
		  gpio : data => {
			var list = [];
			[ 'Pins: &emsp; D4', 'RS', 'D5', 'RW', 'D6', 'E', 'D7' ].forEach( ( k, i ) => {
				list.push( [ k, 'select', { kv: UTIL.board2bcm, sameline: i % 2 == 0 && k !== 'D7' } ] );
			} );
			INFO( {
				  ...UTIL.lcdchar.json
				, tab          : [ () => SETTING( 'lcdchar i2c', CONFIG.lcdchar ), '' ]
				, message      : UTIL.gpiosvg
				, list         : UTIL.lcdchar.list( list )
				, boxwidth     : 70
				, values       : data.values
				, checkchanged : S.lcdchar && data.current === 'gpio'
			} );
		}
		, i2c  : data => {
			var list = [
				  [ 'Address',    'radio',  { kv: data.address } ]
				, [ 'Chip',       'select', { kv: {
													  'Auto-detect'       : 'auto'
													, 'AiP31068'          : 'AiP31068'
													, 'MCP23008'          : 'MCP23008'
													, 'MCP23017 (Bank A)' : 'MCP23017'
													, 'MCP23017 (Bank B)' : 'MCP23017B'
													, 'PCF8574'           : 'PCF8574'
													, 'ST7032i'           : 'ST7032i'
													, 'US2066 / SSD1311'  : 'US2066'
													, 'WS0010 / RS0010'   : 'WS0010'
												}
												, nosort: true
											} ]
				, [ 'OLED color', 'select', { kv: {
													  White   : '#ffffff'
													, Warm    : '#ffbe6e'
													, Amber   : '#ff8c00'
													, Orange  : '#ff5000'
													, Red     : '#ff0000'
													, Green   : '#00ff00'
													, Blue    : '#0000ff'
													, Cyan    : '#00ffff'
													, Ice     : '#8cdcff'
													, Magenta : '#ff00ff'
													, Purple  : '#8c00ff'
													, Yellow  : '#ffdc00'
												}
											} ]
			];
			INFO( {
				  ...UTIL.lcdchar.json
				, tab          : [ '', () => SETTING( 'lcdchar gpio', CONFIG.lcdchar ) ]
				, list         : UTIL.lcdchar.list( list )
				, values       : data.values
				, checkchanged : S.lcdchar && data.current === 'i2c'
				, beforeshow   : () => {
					$( '#infoList select' ).eq( 0 ).on( 'input', function() {
						$( '#infoList tr' ).eq( 6 ).toggleClass( 'hide', ! /^[UW]/.test( this.value ) );
					} ).trigger( 'input' );
					
				}
			} );
		}
		, json : {
			  icon       : 'lcdchar'
			, title      : 'Character LCD'
			, tablabel   : [ 'I&#178;C', 'GPIO' ]
			, beforeshow : () => $( '#infoList label' ).css( 'width', '70px' )
			, cancel   : SWITCH.cancel
			, ok       : () => {
				var val = _INFO.val();
				if ( ! /^[UW]/.test( val.CHIP[ 0 ] ) ) delete val.COLOR;
				COMMON.json.save( 'lcdchar', val );
				SWITCH.enable();
			}
		}
		, list : list => [
			  [ 'Type',                 'hidden' ]
			, [ 'Size',                 'radio',  { kv: { '20x4': 20, '16x2': 16 }, colspan: 3 } ]
			, [ 'Character Map',        'radio',  { kv: [ 'A00', 'A02' ],           colspan: 3 } ]
			, ...list
			, [ 'Idle sleep <gr>(60s)</gr>', 'checkbox' ]
		]
	}
	, ledcalc       : () => {
		INFO( {
			  icon       : 'vuled'
			, title      : 'LED Resister Calculator'
			, list       : [
				  [ 'GPIO <gr>(V)</gr>',                'number' ]
				, [ 'Current <gr>(mA)</gr>',            'number' ]
				, [ 'LED forward voltage <gr>(V)</gr>', 'number' ]
				, [ 'Resister <gr>(&#8486;)</gr>',      'number' ]
			]
			, boxwidth   : 70
			, values     : [ 3.3, 5 ]
			, focus      : 2
			, beforeshow : () => {
				$( '#infoList input' ).prop( 'disabled', 1 );
				$( '#infoList input' ).eq( 2 )
					.prop( 'disabled', 0 )
					.on( 'input', function() {
						var fv = $( this ).val();
						if ( fv > 3.3 ) {
							var ohm = '( > 3.3V)';
						} else {
							var ohm = fv ? Math.round( ( 3.3 - fv ) / 0.005 ) : '';
						}
						$( '#infoList input' ).eq( 3 ).val( ohm );
					} );
			}
			, okno       : true
		} );
	}
	, mount         : {
		  mount   : values => {
			if ( ! values || values === 'nfs' ) {
				if ( values ) {
					values = {
						  PROTOCOL : 'nfs'
						, NAME     : ''
						, IP       : COMMON.ipSub( S.ip )
						, SHARE    : ''
						, OPTIONS  : ''
					}
				} else {
					values = {
						  PROTOCOL : 'cifs'
						, NAME     : ''
						, IP       : COMMON.ipSub( S.ip )
						, SHARE    : ''
						, USR      : ''
						, PASSWORD : ''
						, OPTIONS  : ''
					}
				}
			}
			var nfs        = values.PROTOCOL === 'nfs';
			var tab        = nfs ? [ UTIL.mount.mount, '' ] : [ '', () => UTIL.mount.mount( 'nfs' ) ];
			var shareddata = SW.id === 'shareddata';
			if ( shareddata ) tab.push( UTIL.mount.rServer );
			SW.icon        = 'networks';
			SW.title       = shareddata ? 'Shared Data Server' : 'Add Network Storage';
			var suffix     = { suffix: '<wh>*</wh>' }
			var list       = [
				  [ 'Type',      'hidden' ]
				, [ 'Name',      'text', shareddata ? '' : suffix ]
				, [ 'Server IP', 'text', suffix ]
				, [ 'Share',     'text', suffix ]
				, [ 'User',      'text']
				, [ 'Password',  'password' ]
				, [ 'Options',   'text' ]
			];
			if ( nfs ) list.splice( 4, 2 );
			INFO( {
				  ...SW
				, tablabel   : shareddata ? UTIL.mount.tab : [ 'SMB<gr> / CIFS</gr>', 'NFS' ]
				, tab        : tab
				, list       : list
				, values     : values
				, focus      : shareddata ? 1 : 0
				, checkblank : [ 0, 2 ]
				, checkip    : [ 1 ]
				, beforeshow : () => {
					var $input = $( '#infoList input' );
					var $name  = $input.eq( 1 );
					$input.eq( 3 ).prop( 'placeholder', nfs ? 'Share path on server' : 'Share name on server' );
					$input.last().prop( 'placeholder', '(optional)' );
					if ( shareddata ) {
						$name
							.val( 'data' )
							.prop( 'disabled', true );
					} else {
						$name.prop( 'placeholder', 'Name to display in Library' );
						$name.on( 'input', function() {
							setTimeout( () => $name.val( $name.val().replace( /\//g, '' ) ), 0 );
						} );
					}
				}
				, cancel     : SWITCH.cancel
				, ok         : () => {
					var infoval = _INFO.val();
					var name    = infoval.NAME;
					if ( ! shareddata && [ 'data', 'NVME', 'SATA', 'SD', 'USB' ].includes( name ) ) {
						_INFO.warning( SW.icon, SW.title, 'Name <c>'+ name +'</c> reserved for '+ ICON( 'networks' ) +' Shared Data', () => {
							UTIL.mount[ 'PROTOCOL' in values ? 'mount' : 'rServer' ]( infoval );
						} );
						return
					}

					infoval.SHAREDDATA = shareddata;
					var keys = Object.keys( infoval );
					var vals = Object.values( infoval );
					NOTIFY( SW.icon, SW.title.replace( ' Server', '' ), shareddata ? 'Enable ...' : 'Add ...' );
					UTIL.mount.set( [ ...vals, 'CMD '+ keys.join( ' ' ) ], infoval );
				}
			} );
		}
		, rServer : values => {
			INFO( {
				  ...SW
				, tablabel  : UTIL.mount.tab
				, tab       : [ UTIL.mount.mount, () => UTIL.mount.mount( 'nfs' ), '' ]
				, list      : [ 'Server IP', 'text' ]
				, values    : values || { IP: I.active && I.values ? _INFO.val().IP : COMMON.ipSub( S.ip ) }
				, checkip   : [ 0 ]
				, cancel    : SWITCH.cancel
				, ok        : () => {
					var infoval = _INFO.val();
					NOTIFY( SW.icon, SW.title, 'Connect Server rAudio ...' );
					UTIL.mount.set( [ infoval.IP, true, 'CMD IP SHAREDDATA' ], infoval );
				}
			} );
		}
		, set     : ( args, values ) => {
			BASH( [ 'settings/system-mount.sh', 'cmd', ...args ], error => {
				if ( error ) {
					_INFO.warning( SW.icon, SW.title, '<wh>Mount failed:</wh><br><br>'+ error, () => {
						UTIL.mount[ 'PROTOCOL' in values ? 'mount' : 'rServer' ]( values );
					} );
				}
			} );
		}
		, tab     : [ 'SMB<gr> / CIFS</gr>', 'NFS', ICON( 'nfsserver' ) +' rAudio' ]
	}
	, option        : {
		  i2smodule : () => {
			if ( $( '#i2smodule option' ).length > 2 ) {
				if ( $( '#divi2smodule' ).hasClass( 'hide' ) ) {
					UTIL.i2smodule.show();
					setTimeout( () => $( '#i2smodule' ).next().trigger( 'click' ), 0 );
				}
			} else {
				SETTING( 'i2slist', list => {
					$( '#i2smodule' ).html( COMMON.select.option( list, 'nosort' ) );
					UTIL.i2smodule.selected();
					UTIL.i2smodule.show();
					$( '#i2smodule' ).next().trigger( 'click' );
				} );
				return true
			}
		}
		, timezone  : () => {
			if ( $( '#timezone option' ).length < 3 ) {
				SETTING( 'timezonelist', list => {
					$( '#timezone' )
						.html( COMMON.select.option( list, 'nosort' ) )
						.val( S.timezone )
						.next().trigger( 'click' );
				} );
				return true
			}
		}
	}
	, powerbutton   : {
		  sw : values => {
			INFO( {
				  ...SW
				, tablabel     : [ 'Generic', 'Audiophonic' ]
				, tab          : [ '', UTIL.powerbutton.ap ]
				, message      : UTIL.gpiosvg
				, list         : [
					  [ ICON( 'tag gr' ), ICON( 'gpiopins gr' ) +'Pin' ]
					, [ 'On',  'select', { 5: 3 } ]
					, [ 'Off', ...select_pins ]
					, [ 'LED', ...select_pins ]
				]
				, boxwidth     : 70
				, values       : values
				, checkchanged : S.powerbutton
				, beforeshow   : () => $( '.pwr' ).removeClass( 'hide' )
				, cancel       : SWITCH.cancel
				, ok           : SWITCH.enable
				, fileconf     : true
			} );
		}
		, ap : () => {
			INFO( {
				  ...SW
				, tablabel     : [ 'Generic', 'Audiophonic' ]
				, tab          : [ () => SETTING( 'powerbutton', UTIL.powerbutton.sw ), '' ]
				, list         : [ 'Power management module', 'checkbox' ]
				, checkchanged : S.powerbutton
				, values       : { ON: true }
				, cancel       : SWITCH.cancel
				, ok           : SWITCH.enable
			} );
		}
	}
	, refresh       : () => {
		var $this = $( '.refresh' );
		if ( $this.hasClass( 'blink' ) ) {
			clearInterval( V.intstatus );
			$this
				.removeClass( 'i-refresh blink i-flash wh' )
				.addClass( 'i-refresh' );
			return
		}

		$this.addClass( 'blink wh' );
		V.intstatus = setInterval( () => {
			BASH( 'system-data.sh status', data => {
				$( '#divstatus .value' ).html( data );
				$this.toggleClass( 'i-refresh blink i-flash' );
				setTimeout( () => $this.toggleClass( 'i-refresh blink i-flash' ), 300 );
			} );
		}, 10000 );
		}
	, relays        : {
		  css    : () => {
			$( '#infoList td' ).css( { 'padding-right': 0, 'text-align': 'left' } );
			$( '#infoList td:first-child' ).remove();
		}
		, name   : data => {
			var name   = data.names;
			var keys   = Object.keys( name );
			var values = [];
			keys.forEach( p => values.push( p, name[ p ] ) );
			var list   = [
				  [ '', ICON( 'gpiopins gr' ) +'Pin', { sameline: true } ]
				, [ '', ICON( 'tag gr' ) +' Name' ]
			];
			var kL     = keys.length;
			for ( let i = 0; i < kL; i++ ) {
				list.push( [ '', 'select', { kv: UTIL.board2bcm, width: 80, sameline: true } ], [ '', 'text' ] );
			}
			INFO( {
				  ...SW
				, tablabel     : UTIL.relays.tab
				, tab          : [ () => UTIL.relays.order( data ), '' ]
				, message      : UTIL.gpiosvg
				, list         : list
				, boxwidth     : 160
				, propmt       : true
				, checkblank   : true
				, checkchanged : S.relays
				, checkunique  : true
				, values       : values
				, beforeshow   : () => {
					UTIL.relays.css();
					$( '#infoList' ).on( 'click', '.i-power', function() {
						BASH( [ 'relays.sh', $this.hasClass( 'grn' ) ? '' : 'off' ] );
					} );
					_INFO.addRemove();
				}
				, cancel       : SWITCH.cancel
				, ok           : () => UTIL.relays.set( data )
			} );
		}
		, order  : data => {
			var pin    = data.relays;
			var names  = {}
			$.each( data.names, ( k, v ) => { names[ v ] = k } );
			var step   = { step: 1, min: 0, max: 10 }
			var list   = [
				  [ '', ICON( 'power grn' ) +' On <gr>(s)</gr>',  { colspan: 2, sameline: true } ]
				, [ '', ICON( 'power red' ) +' Off <gr>(s)</gr>', { colspan: 2 } ]
			];
			var values = [];
			var pL     = pin.ON.length;
			for ( let i = 0; i < pL; i++ ) {
				var width  = window.innerWidth > 410 ? 180 : window.innerWidth / 2 -20;
				var param = { kv: names, width: width, colspan: 2 };
				list.push(
					  [ '', 'select', { ...param, sameline: true } ]
					, [ '', 'select', param ]
				);
				values.push( pin.ON[ i ], pin.OFF[ i ] );
				if ( i < pL - 1 ) {
					list.push(
						  [ '', 'number', { updn: step, sameline: true } ]
						, [ '', 'number', { updn: step } ]
					);
					values.push( pin.OND[ i ], pin.OFFD[ i ] );
				} else {
					var idle = ICON( 'stoptimer yl' ) +' Idle to Off <gr>(m)</gr>';
					list.push(
						  [ idle, 'checkbox', { sameline: true, colspan: 2 } ]
						, [ '',   'number',   { updn: { step: 1, min: 2, max: 30 } } ]
					);
					values.push( pin.TIMERON );
					values.push( pin.TIMER );
				}
			}
			INFO( {
				  ...SW
				, tablabel     : UTIL.relays.tab
				, tab          : [ '', () => UTIL.relays.name( data ) ]
				, list         : list
				, boxwidth     : 70
				, lableno      : true
				, values       : values
				, checkchanged : S.relays
				, beforeshow   : () => {
					UTIL.relays.css();
					var $tdtimer = $( '#infoList tr:last td' );
					var $timer   = $tdtimer.slice( 1 );
					$tdtimer.eq( 0 ).css( { height: '40px','text-align': 'right' } );
					$timer.toggleClass( 'hide', ! pin.TIMERON );
					$( '#infoList' ).on( 'input', 'select', function() {
						var $select = $( '#infoList select' );
						var von   = [];
						var voff  = [];
						$select.each( ( i, el ) => {
							var ar = i % 2 ? von : voff;
							ar.push( $( el ).val() );
						} );
						if ( von.length !== new Set( von ).size || voff.length !== new Set( voff ).size ) {
							BANNER( SW.icon, SW.title, 'Duplicate devices', 6000 );
						}
					} );
					$( '#infoList input:checkbox' ).on( 'input', function() {
						$timer.toggleClass( 'hide', ! $( this ).prop( 'checked' ) );
					} );
				}
				, cancel       : SWITCH.cancel
				, ok           : () => UTIL.relays.set( data )
			} );
		}
		, set    : data => {
			var order   = data.relays;
			var name    = data.names;
			var v       = _INFO.val();
			var tabname = I.tab[ 0 ];
			if ( tabname ) {
				v.forEach( ( el, i ) => i % 2 ? name[ p ] = el : p = el );
				var on = Object.keys( name );
				if ( on.sort().join() !== order.ON.slice().sort().join() ) {
					order.ON  = on;
					order.OFF = on.slice().reverse();
				}
			} else {
				var pL = order.ON.length;
				for ( let i = 0; i < pL; i++ ) {
					var j          = i * 4;
					order.ON[ i ]  = v[ j ];
					order.OFF[ i ] = v[ j + 1 ];
					if ( i < pL - 1 ) {
						order.OND[ i ]  = v[ j + 2 ];
						order.OFFD[ i ] = v[ j + 3 ];
					} else {
						order.TIMER = v[ v.length - 1 ];
						order.TIMERON = v[ v.length - 2 ];
					}
				}
			}
			var keys    = Object.keys( data.relays );
			var pins    = [];
			keys.forEach( k => {
				var val =  order[ k ];
				if ( Array.isArray( val ) ) val = val.join( ' ' );
				pins.push( val );
			} );
			if ( S.relays || ! tabname ) {
				NOTIFY_COMMON();
				BASH( [ 'relays', ...pins, 'CFG '+ keys.join( ' ' ) ] );
				COMMON.json.save( 'relays', name );
			} else {
				UTIL.relays.order( data );
			}
		}
		, tab    : [ ICON( 'power' ) +' Sequence', ICON( 'tag' ) +' Pin - Name' ]
	}
	, renderStorage : () => {
		var html = '';
		S.list.storage.forEach( list => {
			if ( list.mountpoint == '/mnt/NAS' ) return

			var mp     = list.mountpoint;
			var icon   = list.icon;
			var fs     = list.fs;
			var source = list.source;
			var size   = list.size;
			var cls    = list.mounted ? 'mounted' : 'profile';
			if ( size[ 0 ] === 'u' ) cls += ' unformat';
			if ( S.nfsserver ) cls += ' server';
			if ( source.replace( /.*:/, '' ) === '/mnt/MPD/NAS' ) {
				cls += ' client';
			} else if ( source === S.formatting ) {
				icon += ' blink';
			}
			html      += '<li class="'+ cls +' '+ icon +'" data-id="'+ source +'" data-mountpoint="'+ ( mp || size ) +'">'+ ICON( icon );
			if ( mp )     html +='<dot></dot>'+ mp.slice( 9 );
			if ( fs )     html += ' <c>'+ fs +'</c>';
			if ( size )   html += ' '+ size;
			if ( source ) html += ' <c>'+ source +'</c>';
			html      += '</li>';
		} );
		LIST.render( 'storage', html );
		BANNER_HIDE();
	}
	, restoreReset  : () => {
		INFO( {
			  ...SW
			, tablabel : [ 'From Backup', 'Reset To Default' ]
			, tab      : [ () => $( '#restore' ).triger( 'click' ), '' ]
			, list     : [
				  [ 'Keep Library data',     'checkbox' ]
				, [ 'Keep Network settings', 'checkbox' ]
			]
			, oklabel  : ICON( 'set0' ) +'Reset'
			, okcolor  : V.orange
			, ok       : () => {
				NOTIFY_COMMON( 'Reset to default ...' );
				BASH( [ 'settings/system-datareset.sh', 'cmd', ..._INFO.val(), 'CMD KEEPLIBRARY KEEPNETWORK' ] );
				COMMON.loader();
			}
		} );
		$( '#restore' ).prop( 'checked', 0 );
	}
	, server        : {
		  mirror : () => {
			NOTIFY_COMMON( 'Get mirror server list ...' );
			SETTING( 'servermirror', data => {
				BANNER_HIDE();
				SW.id = 'mirror';
				INFO( {
					  ...SW
					, tablabel     : [ 'Time', 'Package Mirror' ]
					, tab          : [ () => SETTING( 'serverntp', UTIL.server.ntp ), '' ]
					, list         : [ 'Mirror', 'select', data.list ]
					, boxwidth     : 240
					, values       : data.values
					, checkchanged : true
					, ok           : SWITCH.enable
				} );
			} );
		}
		, ntp    : () => {
			SETTING( 'serverntp', data => {
				SW.id    = 'ntp';
				SW.title = 'Servers';
				if ( ! data.rpi01 ) {
					SW.tablabel = [ 'Time', 'Package Mirror' ];
					SW.tab      = [ '', UTIL.server.mirror ];
				}
				INFO( {
					  ...SW
					, list         : [ 'NTP', 'text' ]
					, boxwidth     : 240
					, values       : data.values
					, checkchanged : true
					, checkblank   : [ 0 ]
					, ok           : SWITCH.enable
				} );
			} );
		}
	}
	, warnFormat    : () => {
		BANNER( 'format blink', 'Local Storage', 'Formatting ...', 6000 );
	}
	, wm5102        : () => {
		SETTING( 'audio-wm5102', data => {
			var icon   = 'i2s';
			var output = $( '#i2smodule' ).find( ':selected' ).text();
			INFO( {
				  icon         : icon
				, title        : output
				, list         : [ 'Output', 'select', {
					  Headphones : 'HPOUT1 Digital'
					, 'Line out' : 'HPOUT2 Digital'
					, SPDIF      : 'SPDIF Out'
					, Speakers   : 'SPKOUT Digital'
				} ]
				, boxwidth     : 130
				, values       : data.outputtype
				, checkchanged : S.i2smodule
				, ok           : () => {
					NOTIFY( icon, output, 'Change ...' );
					BASH( [ 'i2smodule', 'cirrus-wm5102', output, _INFO.val(), 'CMD APLAYNAME OUTPUT OUTPUTTYPE' ] );
				}
			} );
		} );
	}
}
var select_pins   = [ 'select', UTIL.board2bcm ];

function onPageInactive() {
	clearInterval( V.intstatus );
}
function renderPage() {
	$( '#divsystem .value' ).html( S.system );
	$( '#divstatus .value' ).html( S.status );
	UTIL.renderStorage();
	if ( 'bluetooth' in S || 'wlan' in S ) {
		if ( 'bluetooth' in S ) {
			$( '#divbluetooth .col-l' )
				.toggleClass( 'single', ! S.bluetooth )
				.toggleClass( 'status', S.bluetooth );
			$( '#bluetooth' ).toggleClass( 'disabled', S.btconnected );
		} else {
			$( '#divbluetooth' ).addClass( 'hide' );
		}
		if ( 'wlan' in S ) {
			var wlandisabled = '';
			if ( S.ap ) {
				wlandisabled = LABEL_ICON( 'Access Point', 'ap' ) +' is currently enabled.';
			} else if ( S.wlanconnected ) {
				wlandisabled = LABEL_ICON( 'Wi-Fi', 'wifi' ) +' is currently connected.';
			}
			DISABLE( 'wlan', wlandisabled );
			$( '#divwlan .col-l' )
				.toggleClass( 'single', ! S.wlan )
				.toggleClass( 'status', S.wlan );
		} else {
			$( '#divwlan' ).addClass( 'hide' );
		}
	} else {
		$( '#divbluetooth' ).parent().addClass( 'hide' );
	}
	$( '#audio' ).toggleClass( 'disabled', ! S.audiocards );
	var option = '<option></option><option selected>';
	if ( $( '#i2smodule option' ).length > 2 ) {
		UTIL.i2smodule.selected();
	} else {
		$( '#i2smodule' ).html( option + ( S.audiooutput || '(None / Auto detect)' ) +'</option>' );
	}
	UTIL.i2smodule[ S.i2smodule ? 'show' : 'hide' ]();
	[ 'bluetooth', 'wlan' ].forEach( id => {
		if ( ! S[ id ] && ! $( '#code'+ id ).hasClass( 'hide' ) ) $( '#code'+ id ).addClass( 'hide' );
	} );
	$( '#powerbutton' ).toggleClass( 'disabled', S.mpd_oled );
	$( '#mpd_oled' ).toggleClass( 'disabled', S.powerbutton );
	$( '#divsoundprofile' ).toggleClass( 'hide', ! S.lan );
	$( '#hostname' )
		.val( S.hostname )
		.removeClass( 'disabled' );
	$( '#avahiurl' ).text( S.hostname +'.local' );
	if ( $( '#timezone option' ).length > 2 ) {
		$( '#timezone' ).val( S.timezone );
	} else {
		$( '#timezone' ).html( option + ( S.timezone.replace( '/', ' · ' ) +' ('+ S.timezoneoffset +')' ) +'</option>' );
	}
	$( '#divtemplimit' ).toggleClass( 'hide', ! S.rpi3plus );
	$( '#shareddata' ).toggleClass( 'disabled', S.nfsserver );
	$( 'a[ href ]' ).prop( 'tabindex', -1 );
	CONTENT();
}
var infoToggle = _INFO.toggle;
_INFO.toggle   = () => { // append existing function
	infoToggle.apply( this );
	if ( ! $( '#infoList svg' ).length ) return
	
	BASH( 'data-config.sh gpiostate', state => {
		$( '#infoList circle[ data-bcm ]' ).each( ( i, el ) => {
			var $el = $( el );
			$el.toggleClass( 'on', state[ $el.data( 'bcm' ) ] );
		} );
		$( '#infoList' ).on( 'click', 'circle', function( e ) {
			var p = $( this ).data( 'bcm' );
			var on  = ! state[ p ];
			state[ p ] = on;
			$( '#infoList circle[ data-bcm="'+ p +'" ]' ).toggleClass( 'on', on );
			BASH( [ 'gpiotoggle', p +'='+ on, 'CMD PIN' ] );
		} );
	}, 'json' );
}

$( function() { // document ready start >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>

$( '.power' ).on( 'click', COMMON.power );
$( '.img' ).on( 'click', function() {
	function htmlLegend( data, key, val ) {
		if ( typeof data !== 'object' ) data = [ [ data, key, val ] ];
		var html = '';
		data.forEach( el => {
			html += '<c>'+ el[ 1 ] +':<a class="'+ el[ 0 ] +'">'+ el[ 2 ] +'</a></c> ';
		} );
		return html
	}
	var name    = $( this ).data( 'name' );
	var gpiopin = '<p class="gpiopins">';
	var vcc1    = htmlLegend( 'ora', 'VCC', 1 );
	var scasdl  = htmlLegend( [ [ 'bll', 'SDA', 3 ], [ 'bll', 'SCL', 5 ] ] );
	var gnd     = '<br><c>GND</c> : any black <span style="color: #000">●</span> pin';
	var title   = {
		  lcd           : [ 'TFT 3.5" LCD' ]
		, lcdchar       : [ 'Character LCD' ]
		, mpd_oled      : [ 'Spectrum OLED' ]
		, powerbutton   : [ 'Power Button',   'power' ]
		, relays        : [ 'Relays Module' ]
		, rotaryencoder : [ 'Rorary Encoder', 'volume' ]
		, vuled         : [ 'VU LED',         'vuled' ]
	}
	var txt     = {
		  lcdchar       : gpiopin
						+'<br>GPIO : '+ htmlLegend( [
								  [ 'red', 'VCC',   4 ]
								, [ 'grn', 'RS',   15 ]
								, [ 'grn', 'RW',   18 ]
								, [ 'grn', 'E',    16 ]
								, [ 'grn', 'D4-7', '21-24' ]
							] )
						+ '<br>I²C'+ COMMON.sp( 21 ) +': '+ vcc1 + htmlLegend( 'red', '5V', 4 ) + scasdl
						+ gnd
						+'</p><br>'+ ICON( 'warning yl' ) +' I²C VCC - 5V to 3.3V modification'
						+'<br><img style="margin: 5px 0 0; width: 120px; height: auto;" src="/assets/img/i2cbackpack.jpg">'
		, mpd_oled      : gpiopin
						+ '<br>I²C:'+ scasdl
						+ '<br>SPI:'+ htmlLegend( [
								  [ 'grn', 'CLK', 23 ]
								, [ 'grn', 'MOS', 19 ]
								, [ 'grn', 'RES', 22 ]
								, [ 'grn', 'DC',  18 ]
								, [ 'grn', 'CS',  24 ]
							] )
						+ '<br>'+ vcc1
						+ gnd
						+'</p>'
		, relays        : '<br><br>Jumper <c>High/Low Level Trigger</c>: <c>High</c>'
		, rotaryencoder : gpiopin
						 +'<br><c>CLK, DT, SW</c> : any green <grn>●</grn> pins'
						 +'<br><c>+</c> : not use'
						 + gnd
						 +'</p>'
	}
	var list    = '<br><img src="/assets/img/'+ name +'.jpg">';
	if ( name in txt ) list += txt[ name ];
	var pinhide = {
		  lcdchar  : [ 40, 38, 37, 36, 35, 33, 32, 31, 29, 26,     19,         13, 12, 11, 10, 8, 7 ]
		, mpd_oled : [ 40, 38, 37, 36, 35, 33, 32, 31, 29, 26, 21,     16, 15, 13, 12, 11, 10, 8, 7 ]
	}
	INFO( {
		  icon       : title[ name ][ 1 ] || name
		, title      : title[ name ][ 0 ]
		, message    : [ 'lcd', 'powerbutton', 'relays', 'vuled' ].includes( name ) ? '' : UTIL.gpiosvg
		, list       : list
		, beforeshow : () => {
			if ( name in pinhide ) {
				pinhide[ name ].forEach( n => {
					$( '.board .p'+ n ).addClass( 'hide' );
					$( '.bcm .p'+ UTIL.board2bcm[ n ] ).addClass( 'hide' );
				} );
			}
			$( '#infoList svg .power' ).toggleClass( 'hide', [ 'mpd_oled', 'rotaryencoder' ].includes( name ) );
			$( '#infoList svg .mpd_oled' ).toggleClass( 'hide', name !== 'mpd_oled' );
		}
		, okno       : true
	} );
} );
$( '.refresh' ).on( 'click', UTIL.refresh );
$( '.addnas' ).on( 'click', function() {
	if ( S.formatting ) {
		UTIL.warnFormat();
		return
	}

	SW = { icon: 'networks' }
	UTIL.mount.mount();
} );
$( '#storage' ).on( 'click', 'li', function( e ) {
	if ( S.formatting ) {
		UTIL.warnFormat();
		return
	}

	var $li = $( this );
	if ( $li.hasClass( 'client' ) ) {
		BANNER( 'networks', 'Shared Data', 'Server rAudio client' );
		return
	}

	if ( MENU.isActive( $li, e ) ) return

	if ( $li.find( '.i-microsd' ).length ) {
		$( '#menu a' ).addClass( 'hide' );
		$( '#menu .info' ).removeClass( 'hide' );
	} else {
		var c = {};
		[ 'mounted', 'networks', 'server', 'shareddata', 'unformat', 'usb' ].forEach( k => {
			c[ k ] = $li.hasClass( k );
		} );
		$( '#menu .info' ).toggleClass( 'hide', c.networks );
		$( '#menu .forget' ).toggleClass( 'hide', c.usb || c.unformat );
		$( '#menu .mount' ).toggleClass( 'hide', c.mounted || c.unformat );
		$( '#menu .unmount' ).toggleClass( 'hide', ! c.mounted || c.unformat || c.server );
		$( '#menu .sleep' ).toggleClass( 'hide', c.usb || c.unformat );
		$( '#menu .format' ).toggleClass( 'hide', ! c.unformat );
		$( '#menu' ).find(  '.forget, .unmount' ).toggleClass( 'disabled', c.shareddata || c.server );
	}
	MENU.show( $li );
} );
$( '#i2smodule' ).on( 'input', function() {
	var aplayname = this.value;
	var output    = $( this ).find( ':selected' ).text();
	var icon      = 'i2smodule';
	var title     = 'Audio - I²S';
	if ( aplayname === S.audioaplayname && output === S.audiooutput ) return

	if ( aplayname === 'cirrus-wm5102' ) {
		UTIL.wm5102();
	} else {
		BASH( [ 'i2smodule', aplayname, output, 'CMD APLAYNAME OUTPUT' ] );
		if ( ! aplayname ) {
			UTIL.i2smodule.hide();
			var msg = 'Disable ...';
		} else {
			var msg = S.i2smodule ? 'Change ...' : 'Enable ...';
		}
		NOTIFY( icon, title, msg );
	}
} );
$( '#ledcalc' ).on( 'click', UTIL.ledcalc );
$( '#hostname' ).on( 'click', UTIL.hostname );
$( '#divtimezone' ).on( 'click', '.select', function() {
	setTimeout( () => {
		$( '#divtimezone li' ).eq( 0 ).toggleClass( 'disabled', ! S.online );
	}, 300 );
} );
$( '#timezone' ).on( 'input', function( e ) {
	var timezone = this.value;
	if ( timezone === S.timezone ) return

	NOTIFY( 'timezone', 'Timezone', 'Change ...' );
	BASH( [ 'timezone', timezone, 'CMD TIMEZONE' ] );
} );
$( '.listtitle' ).on( 'click', function( e ) {
	var $target  = $( e.target );
	var $this    = $( this );
	var $list    = $this.next();
	if ( $this.hasClass( 'backend' ) ) {
		if ( ! $target.is( 'a' ) ) return

		var active = $target.hasClass( 'wh' );
		$( '.listtitle a' ).removeAttr( 'class' );
		if ( active ) {
			$list.empty();
			return
		}

		var timeout = setTimeout( () => BANNER( 'system blink', 'Backend', 'List ...', -1 ), 1000 );
		BASH( 'data-config.sh packagelist '+ $target.text(), data => {
			clearTimeout( timeout );
			$list.html( data );
			$target.addClass( 'wh' );
			if ( V.localhost ) $( '.list a' ).removeAttr( 'href' );
			BANNER_HIDE();
		} );
	} else {
		$this.toggleClass( 'active' );
		$list.toggleClass( 'hide' );
		if ( V.localhost ) $( '.list a' ).remove();
	}
} );
$( '#menu a' ).on( 'click', function( e ) {
	var cmd = MENU.command( $( this ), e );
	if ( ! cmd || S.formatting ) return

	var $li        = $( 'li.active' );
	var mountpoint = $li.data( 'mountpoint' );
	var source     = $li.data( 'id' );
	var icon       = $li.find( 'i' ).prop( 'class' ).slice( 2 );
	var title      = ( icon === 'nas' ? 'Network' : 'Local' ) +' Storage';
	switch ( cmd ) {
		case 'forget':
		case 'unmount':
			if ( S.updating ) {
				BANNER( 'library blink', 'Library Database', 'Update ...' );
				return
			}

			NOTIFY( icon, title, COMMON.capitalize( cmd ) +' ...' );
			delete V.bannerdelay; // allow hide
			BASH( [ cmd, mountpoint, 'CMD MOUNTPOINT' ] );
			break
		case 'format':
			icon  = 'format';
			title = 'Format Storage';
			INFO( {
				  icon        : icon
				, title       : title
				, list        : [ 'Label', 'text' ]
				, footer      : '(File system: <c>ext4</c>)'
				, checkblank  : true
				, checklength : { 0: [ 16, 'max' ] }
				, ok          : () => {
					_INFO.warning( icon, title, 'All data in <c>'+ source +'</c> will be ERASED!', () => {
						NOTIFY( icon, title, 'Format ...' );
						BASH( [ cmd, source, _INFO.val(), mountpoint === 'unpartitioned', 'CMD DEV LABEL UNPART' ] );
					} );
				}
			} );
			break;
		case 'info':
			STATUS( 'storage', source, 'info' );
			break
		case 'mount':
			NOTIFY( icon, title, 'Mount ...' );
			delete V.bannerdelay;
			BASH( [ 'mount', mountpoint, source, 'CMD MOUNTPOINT SOURCE' ] );
			break;
		case 'sleep':
			var dev = list.source;
			title   = 'HDD Sleep';
			SETTING( 'hddapm '+ dev, values => {
				if ( ! values ) {
					INFO( {
						  icon    : icon
						, title   : title
						, message : '<c>'+ dev +'</c> not support'
					} );
					return
				}

				INFO( {
					  icon         : icon
					, title        : title
					, list         : [ 'Timeout <gr>(min)</gr>', 'number', { updn: { step: 1, min: 1, max: 20 } } ]
					, boxwidth     : 90
					, values       : Math.round( values * 5 / 60 )
					, checkchanged : true
					, ok           : () => {
						NOTIFY( icon, title, 'Change ...' );
						BASH( [ 'hddapm', dev, _INFO.val() * 60 / 5, 'CMD DEV LEVEL' ] );
					}
				} );
			} );
			break
	}
} );

} ); // document ready end <<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<
