// ===== F-7: AUDIO =====
// Procedurally synthesised effects + three ambient loops
// (tools/audio/synth_audio.py) played with flame_audio. Rotation ticks and
// joint clicks use low-latency pools; trail notes rise along the pentatonic
// scale as the snake clears tiles. Respects the Sound / Music settings, pauses
// with the app. Never throws: a device without audio just plays silently.
import 'dart:io' show Platform;

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;

class GameAudio {
  static const tracks = ['music_meadow.m4a', 'music_breeze.m4a', 'music_night.m4a'];
  static const trackNames = ['Meadow', 'Breeze', 'Night'];
  static final _sfx = [
    'sfx_tick', 'sfx_click', 'sfx_star', 'sfx_key', 'sfx_bump', 'sfx_fail', 'sfx_escape',
    'sfx_ui', 'sfx_rest', 'sfx_chapter',
    for (var i = 0; i < 10; i++) 'sfx_note$i',
  ];

  bool sound = true, music = true;
  int track = 0;
  bool _ready = false, _bgmOn = false;
  AudioPool? _tick, _click;

  /// Unit tests have no audio plugin; skip the platform entirely there.
  static bool get _available => kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> init() async {
    if (!_available) return;
    try {
      FlameAudio.audioCache.prefix = 'assets/audio/';
      await FlameAudio.audioCache.loadAll([for (final s in _sfx) '$s.wav']);
      _tick = await FlameAudio.createPool('sfx_tick.wav', maxPlayers: 4);
      _click = await FlameAudio.createPool('sfx_click.wav', maxPlayers: 4);
      FlameAudio.bgm.initialize();
      _ready = true;
    } catch (e) {
      debugPrint('[audio] unavailable: $e');
    }
  }

  void _play(String name, {double volume = 1}) {
    if (!_ready || !sound) return;
    try {
      FlameAudio.play('$name.wav', volume: volume);
    } catch (_) {}
  }

  void tick() {
    if (_ready && sound) _tick?.start(volume: 0.5).catchError((_) => () async {});
  }

  void click() {
    if (_ready && sound) _click?.start(volume: 0.7).catchError((_) => () async {});
  }

  /// Rising pentatonic note for the [n]th cleared tile.
  void note(int n) => _play('sfx_note${n % 10}', volume: 0.55);
  void star() => _play('sfx_star', volume: 0.8);
  void key() => _play('sfx_key', volume: 0.7);
  void bump() => _play('sfx_bump', volume: 0.9);
  void fail() => _play('sfx_fail', volume: 0.7);
  void escape() => _play('sfx_escape', volume: 0.8);
  void ui() => _play('sfx_ui', volume: 0.5);
  void rest() => _play('sfx_rest', volume: 0.6);
  void chapter() => _play('sfx_chapter', volume: 0.9);

  /// Starts/stops/switches the ambient loop to match the settings.
  Future<void> applyMusic() async {
    if (!_ready) return;
    try {
      if (!music) {
        if (_bgmOn) await FlameAudio.bgm.stop();
        _bgmOn = false;
        return;
      }
      await FlameAudio.bgm.play(tracks[track.clamp(0, 2)], volume: 0.45);
      _bgmOn = true;
    } catch (e) {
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
