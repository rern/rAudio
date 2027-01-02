W = {
	  ...W // from common.js
	, counts    : data => {
		COMMON.json.update( C, data );
		if ( V.library && V.libraryhome ) DISPLAY.library();
	}
	, coverart  : data => {
		if ( 'cover' in data ) { // from status-coverart.sh
			var src = data.cover + COMMON.versionHash();
			if ( V.playback ) {
				$( '#coverart' ).attr( 'src', src );
			} else if ( V.library ) {
				if ( 'lipath' in data && V.librarytrack && ! D.hidecover ) {
					if ( $( '.licover .lipath' ).text() === data.lipath ) {
						$( '#liimg' )
							.attr( 'src', src )
							.after( V.icoversave );
					}
				}
			} else if ( V.playlist && V.playlisthome ) {
				PLAYLIST.radioCover( src );
			}
		} else {
			if ( data.type === 'thumbnail' && V.playback ) return
			
			REFRESHDATA();
		}
	}
	, display   : data => {
		if ( 'submenu' in data ) {
			D[ data.submenu ] = data.value;
			DISPLAY.subMenu();
			return
		}
		
		if ( 'updateaddons' in data ) {
			S.updateaddons = data.updateaddons ? true : false;
			PLAYBACK.button.update();
			return
		}
		
		var albumlistchanged = D.albumbyartist !== data.albumbyartist || D.albumyear !== data.albumyear;
		COMMON.json.update( D, data );
		V.coverdefault = ! D.covervu && ! D.vumeter ? V.coverart : V.covervu;
		if ( ! D.covervu && ! D.vumeter ) {
			$( '#vu' ).remove();
		} else if ( ! $( '#vu' ).length ) {
			$.get( '/assets/img/vu.svg', data => $COVERART.after( '<div id="vu">'+ data +'</div>' ), 'text' );
		}
		DISPLAY.bars();
		$( '.content-top .i-back' ).toggleClass( 'left', D.backonleft );
		if ( V.playback ) {
			DISPLAY.playback();
			PLAYBACK.main();
		} else if ( V.library ) {
			if ( V.libraryhome ) {
				DISPLAY.library();
			} else {
				if ( V.librarytrack ) {
					LIBRARY.coverart();
					LIBRARY.padding();
				} else if ( MODE.album() ) {
					if ( albumlistchanged ) $( '.mode.'+ V.mode ).trigger( 'click' );
				}
			}
		} else {
			PLAYBACK.elapsed();
		}
	}
	, library   : data => {
		BANNER_HIDE();
		LIBRARY.home( data.html );
		DISPLAY.library();
	}
	, mpdplayer : data => {
		if ( 'snapserverip' in data && data.snapserverip !== S.snapserverip ) return
		
		clearTimeout( V.debounce );
		V.debounce = setTimeout( () => {
			if ( ! data.control && data.volume == -1 ) { // fix - upmpdcli missing values on stop/pause
				delete data.control;
				delete data.volume;
			}
			UTIL.statusUpdate( data );
			setTimeout( BANNER_HIDE, 3000 );
		}, 300 );
	}
	, mpdupdate : data => {
		S.updating = data.updating;
		PLAYBACK.button.updating();
		if ( S.updating ) {
			BANNER( 'refresh-library blink', 'Library Update', 'Updating ...' );
			return
		}
		
		COMMON.json.update( C, data.counts );
		if ( V.library ) {
			if ( V.libraryhome ) {
				DISPLAY.library();
			} else if ( MODE.file() ) {
				$( '#lib-title a' ).last().trigger( 'click' );
				$( '#lib-list li' ).removeClass( 'nodata' );
			}
		}
		BANNER( 'refresh-library', 'Library Update', 'Done' );
	}
	, option    : data => {
		if ( V.local ) return
		
		if ( 'addons' in data ) {
			PLAYBACK.button.update();
			return
		}
		
		var option = Object.keys( data )[ 0 ];
		S[ option ] = Object.values( data )[ 0 ];
		PLAYBACK.button.options();
	}
	, playlist  : data => {
		if ( V.local || V.sort || $( '.pl-remove' ).length ) return
		
		var btn_controls = D.bars && data.pllength > S.pllength;
		S.pllength       = data.pllength;
		S.position       = data.position;
		var playlisthome = V.playlist && V.playlisthome;
		if ( 'blank' in data ) {
			if ( V.playback ) {
				PLAYBACK.blank();
			} else if ( playlisthome ) {
				PLAYLIST.render.home();
			}
			BANNER_HIDE();
		} else {
			if ( playlisthome ) PLAYLIST.render.home( data );
			if ( btn_controls ) DISPLAY.controls();
		}
	}
	, playlists : data => {
		if ( ! V.playlist || V.sort ) return
		
		PLAYLIST.playlists.addClear();
		var count   = data.count;
		C.playlists = count;
		if ( V.library ) {
			if ( V.libraryhome ) $( '.mode.playlists gr' ).text( count || '' );
		} else if ( V.playlisthome ) {
			$( '#button-pl-playlists' ).toggleClass( 'disabled', count === 0 );
		} else if ( V.playlistlist ) {
			if ( count ) {
				PLAYLIST.playlists.home( data );
			} else {
				$( '#playlist' ).trigger( 'click' );
			}
		} else {
			var name = $( '#pl-title .name' ).text();
			if ( data.name !== name ) return
			
			if ( data.action === 'delete' ) {
				$( '#button-pl-back' ).trigger( 'click' );
			} else if ( data.action === 'rename' ) {
				$( '#pl-title .name' ).html( ICON( 'file-playlist savedlist' ) + data.name );
			}
		}
	}
	, radiolist : data => {
		if ( 'dirdelete' in data ) {
			var path = $( '#lib-path' ).text();
			if ( path === data.dirdelete +'/'+ data.name ) {
				$( '#button-lib-back' ).trigger( 'click' );
			} else if ( path === data.dirdelete ) {
				$( '#lib-list li' ).each( ( i, el ) => {
					var $el = $( el );
					if ( $el.find( '.lipath' ).text() === data.name ) $el.remove();
				} );
			}
			return
		}
		
		if ( 'count' in data ) {
			var count      = data.count;
			C[ data.type ] = count;
			$( '.mode.'+ data.type +' gr' ).text( count ? count.toLocaleString() : '' );
		}
		if ( V.library ) {
			if ( V.librarylist && V.mode === data.type ) $( '#mode-title .lidir' ).last().trigger( 'click' );
		} else if ( V.playlist ) {
			if ( V.playlistlist ) {
				$( '#button-pl-playlists' ).trigger( 'click' );
			} else if ( V.playlisttrack ) {
				PLAYLIST.playlists.list( $( '#pl-title .lipath' ).text() );
			} else {
				PLAYLIST.get();
			}
		}
	}
	, vumeter   : data => $( '#vuneedle' ).css( 'transform', 'rotate( '+ data.val +'deg )' ) // 0-100 : 0-42 degree
}

// page resize -----------------------------------------------------------------
window.addEventListener( 'resize', () => { // resize / rotate
	var wW = window.innerWidth;
	if ( V.wW === wW ) return // wH changes with address bar toggle on scroll up-down
	
	V.wH = window.innerHeight;
	V.wW = wW;
	setTimeout( () => {
		if ( V.playback ) {
			DISPLAY.playback();
			setTimeout( PLAYBACK.main, 50 );
			PLAYBACK.info.scroll();
			if ( $( '#bioimg' ).length ) bioTitleSet();
		} else if ( V.library ) {
			if ( V.librarylist ) {
				if ( V.librarytrack ) $( '.liinfo' ).css( 'width', ( wW - $( '.licoverimg img' ).width() - 50 ) );
				LIBRARY.padding();
			}
		} else {
			PLAYLIST.render.padding();
			if ( V.playlisthome ) {
				setTimeout( () => {
					PLAYLIST.render.width();
					PLAYLIST.render.scroll();
				}, 600 );
			}
		}
		DISPLAY.bars();
		if ( I.active ) _INFO.width( 'resize' );
	}, 0 );
} );

function onPageInactive() {
	if ( D.progress || V.off ) return
	
	UTIL.intervalClear();
	PROGRESS.stop();
}
