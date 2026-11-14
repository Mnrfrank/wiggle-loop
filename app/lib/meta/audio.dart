// ===== F-7: AUDIO =====
// Procedurally synthesised effects + three ambient loops
// (tools/audio/synth_audio.py). Every effect has a few PRELOADED low-latency
// players reused round-robin (creating a player per sound stalled frames on
// Android, one hitch per cleared tile); effects ask for no audio focus so they
// never interrupt the music. Trail notes rise along the pentatonic scale as the
// snake clears tiles. Respects the Sound / Music settings, pauses with the app.
// Never throws: a device without audio just plays silently.
import 'dart:io' show Platform;

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;

/// One effect: [n] players with the clip loaded once, played in turn.
class _Voice {
  _Voice(this.players);
  final List<AudioPlayer> players;
  int _next = 0;

  void play() {
    final p = players[_next];
    _next = (_next + 1) % players.length;
    // a low-latency player stays "playing" until stopped: stop, then restart
    p.stop().then((_) => p.resume()).catchError((_) {});
  }
}

class GameAudio {
  static const tracks = ['music_meadow.m4a', 'music_breeze.m4a', 'music_night.m4a'];
  static const trackNames = ['Meadow', 'Breeze', 'Night'];

  /// Effect -> (volume, players). Ticks/clicks/notes can overlap, so they get more.
  static final Map<String, (double, int)> _sfx = {
    'sfx_tick': (0.5, 3), 'sfx_click': (0.7, 3), 'sfx_star': (0.8, 2), 'sfx_key': (0.7, 2),
    'sfx_bump': (0.9, 1), 'sfx_fail': (0.7, 1), 'sfx_escape': (0.8, 1), 'sfx_ui': (0.5, 2),
    'sfx_rest': (0.6, 1), 'sfx_chapter': (0.9, 1),
    for (var i = 0; i < 10; i++) 'sfx_note$i': (0.55, 1),
  };

  bool sound = true, music = true;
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
  );

  Future<void> init() async {
    if (!_available) return;
    try {
      FlameAudio.audioCache.prefix = 'assets/audio/';
      await FlameAudio.audioCache.loadAll([for (final s in _sfx.keys) '$s.wav']);
      FlameAudio.bgm.initialize();
      Future<AudioPlayer> make(String name, double vol) async {
        final p = AudioPlayer()..audioCache = FlameAudio.audioCache;
        await p.setPlayerMode(PlayerMode.lowLatency);
        if (!kIsWeb) await p.setAudioContext(_fxContext);
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setVolume(vol);
        await p.setSource(AssetSource('$name.wav'));
        return p;
      }

      // every voice is prepared in parallel; each becomes playable as soon as
      // it is ready (a sound asked for earlier is simply skipped)
      _ready = true;
      await Future.wait([
        for (final MapEntry(key: name, value: (vol, n)) in _sfx.entries)
          Future.wait([for (var i = 0; i < n; i++) make(name, vol)]).then((ps) => _voices[name] = _Voice(ps)),
      ]);
    } catch (e) {
      debugPrint('[audio] unavailable: $e');
    }
  }

  void _play(String name) {
    if (!_ready || !sound) return;
    _voices[name]?.play();
  }

  void tick() => _play('sfx_tick');
  void click() => _play('sfx_click');

  /// Rising pentatonic note for the [n]th cleared tile.
  void note(int n) => _play('sfx_note${n % 10}');
  void star() => _play('sfx_star');
  void key() => _play('sfx_key');
  void bump() => _play('sfx_bump');
  void fail() => _play('sfx_fail');
  void escape() => _play('sfx_escape');
  void ui() => _play('sfx_ui');
  void rest() => _play('sfx_rest');
  void chapter() => _play('sfx_chapter');

  /// Starts/stops/switches the ambient loop to match the settings.
  Future<void> applyMusic() async {
    if (!_ready) return;
    try {
      if (!music) {
        if (_bgmOn) await FlameAudio.bgm.stop();
        _bgmOn = false;
        _playing = -1;
        return;
      }
      final t = track.clamp(0, 2);
      if (_bgmOn && _playing == t) return; // already on: another setting changed, keep playing
      _playing = t;
      _bgmOn = true;
      await FlameAudio.bgm.play(tracks[t], volume: 0.45);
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
    if (_ready && _bgmOn && music) FlameAudio.bgm.resume();
  }
}
