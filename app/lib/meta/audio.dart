// ===== F-7: AUDIO =====
// Procedurally synthesised effects + three ambient loops
// (tools/audio/synth_audio.py). Every effect has a few PRELOADED low-latency
// players reused round-robin (creating a player per sound stalled frames on
// Android, one hitch per cleared tile); effects ask for no audio focus so they
// never interrupt the music. Trail notes rise along the pentatonic scale as the
// snake clears tiles. Respects the Sound / Music settings, pauses with the app.
// Never throws: a device without audio just plays silently.
// G-4: the board's click family (lib/meta/feel.dart decides which sound) and a
// fourth, calmest ambient loop ('Still', the default for new players).
import 'dart:io' show Platform;

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;

import 'feel.dart';

/// One effect: [n] players with the clip loaded once, played in turn.
class _Voice {
  _Voice(this.players, this.base);
  final List<AudioPlayer> players;
  final double base; // the mix volume (GameAudio._sfx); the player's level scales it
  int _next = 0;

  void level(double k) {
    for (final p in players) {
      p.setVolume(base * k).catchError((_) {});
    }
  }

  void play() {
    final p = players[_next];
    _next = (_next + 1) % players.length;
    // a low-latency player stays "playing" until stopped: stop, then restart
    p.stop().then((_) => p.resume()).catchError((_) {});
  }
}

/// V-1: the worlds that have their own sounds (GameWorld names).
const List<String> kWorldSounds = ['day', 'night', 'mono', 'desert', 'rain'];

class GameAudio {
  static const tracks = ['music_meadow.m4a', 'music_breeze.m4a', 'music_night.m4a', 'music_still.m4a'];
  static const trackNames = ['Meadow', 'Breeze', 'Night', 'Still'];
  static const musicVolume = 0.36; // the ambience sits under the board's clicks

  /// Effect -> (volume, players). Clicks and key sounds can overlap, so they get more.
  static final Map<String, (double, int)> _sfx = {
    'sfx_star': (0.8, 2), 'sfx_key': (0.7, 2),
    'sfx_bump': (0.8, 1), 'sfx_fail': (0.6, 1), 'sfx_escape': (0.8, 1),
    'sfx_rest': (0.6, 1), 'sfx_chapter': (0.9, 1),
    for (var i = 0; i < 10; i++) 'sfx_note$i': (0.5, 1),
    // O-1: the trail party — a glint on each downbeat, a rising combo, the shimmer wave
    for (var i = 0; i < 4; i++) 'sfx_sparkle$i': (0.34, 2),
    for (var i = 2; i <= 8; i++) 'sfx_combo$i': (0.62, 1),
    'sfx_wave': (0.5, 1),
    for (final s in Feel.sounds) s: (_mix(s), s.startsWith('sfx_rot_') || s.startsWith('sfx_key') || s == 'sfx_link' ? 2 : 1),
    // V-1: each world's own sounds (ZzFX, tools/audio/world_sounds.py): the
    // board's hop knock and two ambient accents, all quiet under the trail notes
    for (final w in kWorldSounds) ...{'sfx_${w}_hop': (0.5, 2), 'sfx_${w}_amb0': (0.42, 1), 'sfx_${w}_amb1': (0.42, 1)},
    // W-1: each world's victory fanfare (Tone.js, tools/audio/fanfares.mjs) + tension / relief / streak (ZzFX)
    for (final w in kWorldSounds) 'sfx_${w}_win': (0.72, 1),
    'sfx_heart': (0.62, 2), 'sfx_relief': (0.55, 1), 'sfx_streak': (0.62, 1),
  };

  /// G-5: the planned mix (loudness measured from the WAVs, as heard):
  /// piece clicks ~ -24 dB, chain chimes ~ -19 (just under the snake's trail
  /// notes, -18: they ring on most turns, so they must never tire the ear),
  /// the closing chord ~ -15 (a moment), keys/switches ~ -24, a refused turn
  /// ~ -23, loose joints and breaks ~ -26.
  static double _mix(String s) {
    if (s.startsWith('sfx_rot_')) return 0.88;
    if (s.startsWith('sfx_chime')) return 0.47;
    return switch (s) {
      'sfx_sealed' => 0.95,
      'sfx_link' => 0.73,
      'sfx_unlink' => 0.6,
      'sfx_locked' => 0.55,
      'sfx_keydown' || 'sfx_keyup' => 0.68,
      _ => 0.7, // switches
    };
  }

  /// Every effect this build loads (a test checks each file exists).
  static Iterable<String> get effects => _sfx.keys;

  bool sound = true, music = true;

  /// C-3: the player's volume levels (0..1) on top of the planned mix.
  double musicLevel = 1, sfxLevel = 1;
  double _sfxApplied = 1;
  int track = 0;
  bool _ready = false, _bgmOn = false;
  int _playing = -1; // the ambient track now playing
  final Map<String, _Voice> _voices = {};

  /// Unit tests have no audio plugin; skip the platform entirely there.
  static bool get _available => kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

  static final AudioContext _fxContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none, // never pause/duck the music
    ),
    // E-9: iOS 'ambient' — mixes with the player's own music and respects the
    // silent switch (the default 'playback' would stop their music)
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  static final AudioContext _musicContext = AudioContext(
    android: const AudioContextAndroid(),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  /// E-9: the app is in front; music never starts while it's in the background.
  bool foreground = true;

  Future<void> init() async {
    if (!_available) return;
    try {
      FlameAudio.audioCache.prefix = 'assets/audio/';
      await FlameAudio.audioCache.loadAll([for (final s in _sfx.keys) '$s.wav']);
      FlameAudio.bgm.initialize();
      // N-1: the music player gets the 'ambient' iOS session too (it only went
      // to the effects, so the music stopped the player's own songs and
      // ignored the silent switch); Android keeps its default
      if (!kIsWeb) await FlameAudio.bgm.audioPlayer.setAudioContext(_musicContext);
      Future<AudioPlayer> make(String name, double vol) async {
        final p = AudioPlayer()..audioCache = FlameAudio.audioCache;
        await p.setPlayerMode(PlayerMode.lowLatency);
        if (!kIsWeb) await p.setAudioContext(_fxContext);
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setVolume(vol * sfxLevel);
        await p.setSource(AssetSource('$name.wav'));
        return p;
      }

      // every voice is prepared in parallel; each becomes playable as soon as
      // it is ready (a sound asked for earlier is simply skipped)
      _ready = true;
      await Future.wait([
        for (final MapEntry(key: name, value: (vol, n)) in _sfx.entries)
          // E-9: the level is applied again as each voice lands (a volume
          // changed while it was being made reaches it too)
          Future.wait([for (var i = 0; i < n; i++) make(name, vol)]).then((ps) => _voices[name] = _Voice(ps, vol)..level(sfxLevel)),
      ]);
    } catch (e) {
      debugPrint('[audio] unavailable: $e');
    }
  }

  void _play(String name) {
    if (!_ready || !sound) return;
    _voices[name]?.play();
  }

  /// A Feel sound by name (rotation clicks, chimes, keys, switches).
  void play(String? name) {
    if (name != null) _play(name);
  }

  /// Rising pentatonic note for the [n]th cleared tile.
  void note(int n) => _play('sfx_note${n % 10}');
  void star() => _play('sfx_star');
  void key() => _play('sfx_key');
  void bump() => _play('sfx_bump');
  void fail() => _play('sfx_fail');
  void escape() => _play('sfx_escape');
  void rest() => _play('sfx_rest');
  void chapter() => _play('sfx_chapter');

  bool _applying = false, _applyAgain = false;

  /// Starts/stops/switches the ambient loop to match the settings.
  /// N-1: one change at a time — a track tap and Music off in quick
  /// succession used to race (the stop landed first, then the play started
  /// the loop with music off); a call during another runs again after it.
  Future<void> applyMusic() async {
    if (_applying) {
      _applyAgain = true;
      return;
    }
    _applying = true;
    try {
      do {
        _applyAgain = false;
        await _applyMusic();
      } while (_applyAgain);
    } finally {
      _applying = false;
    }
  }

  Future<void> _applyMusic() async {
    if (!_ready) return;
    try {
      // C-3: effects follow the player's level (every preloaded player, once per change)
      if (_sfxApplied != sfxLevel) {
        _sfxApplied = sfxLevel;
        for (final v in _voices.values) {
          v.level(sfxLevel);
        }
      }
      if (!music || musicLevel <= 0 || !foreground) {
        // E-9: volume 0 stops the stream (it was decoded on, unheard); hidden: never start
        if (_bgmOn) await FlameAudio.bgm.stop();
        _bgmOn = false;
        _playing = -1;
        return;
      }
      final t = track.clamp(0, tracks.length - 1);
      if (_bgmOn && _playing == t) {
        // already on: another setting changed, keep playing (at the new level)
        await FlameAudio.bgm.audioPlayer.setVolume(musicVolume * musicLevel);
        return;
      }
      _playing = t;
      _bgmOn = true;
      await FlameAudio.bgm.play(tracks[t], volume: musicVolume * musicLevel);
    } catch (e) {
      _bgmOn = false;
      _playing = -1;
      debugPrint('[audio] music: $e');
    }
  }

  void pauseAll() {
    if (_ready && _bgmOn) FlameAudio.bgm.pause();
  }

  void resumeAll() {
    if (_ready && _bgmOn && music) {
      FlameAudio.bgm.resume();
    } else {
      applyMusic(); // E-9: music that never started while hidden starts now
    }
  }
}
