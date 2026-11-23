import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class AnswerSounds {
  AnswerSounds({AudioPlayer Function()? createPlayer})
    : _createPlayer = createPlayer ?? AudioPlayer.new;

  final AudioPlayer Function() _createPlayer;
  final _context = AudioContext(
    android: const AudioContextAndroid(audioFocus: AndroidAudioFocus.none),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );
  AudioPlayer? _player;
  Future<void> _pending = Future.value();
  Object? _owner;
  int _interruption = 0;

  Future<void> play(Object owner, {required bool correct}) {
    _owner = owner;
    final interruption = _interruption;
    return _enqueue(() async {
      if (interruption != _interruption) return;
      final player = _player ??= _createPlayer();
      await player.stop();
      if (interruption != _interruption) return;
      await player.play(
        AssetSource(correct ? 'sounds/correct.mp3' : 'sounds/incorrect.mp3'),
        volume: .55,
        ctx: _context,
      );
    });
  }

  Future<void> stop({Object? owner}) {
    if (owner != null && !identical(_owner, owner)) return Future.value();
    _owner = null;
    _interruption++;
    return _enqueue(() async {
      await _player?.stop();
    });
  }

  Future<void> dispose() {
    _owner = null;
    _interruption++;
    return _enqueue(() async {
      final player = _player;
      _player = null;
      await player?.dispose();
    });
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    // Stop and play on the same player in order, even during rapid taps.
    return _pending = _pending.then((_) async {
      try {
        await operation();
      } on Exception catch (error) {
        debugPrint('Answer sound unavailable: $error');
      }
    });
  }
}
