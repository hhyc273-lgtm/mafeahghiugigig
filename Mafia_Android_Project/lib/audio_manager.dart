import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Locally synthesized original music and effects. No network audio required.
class MafiaAudio {
  MafiaAudio._();
  static final MafiaAudio instance = MafiaAudio._();
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);
  final AudioPlayer _music = AudioPlayer();
  final AudioPlayer _effects = AudioPlayer();
  String _scene = '';
  String _requestedScene = 'day';
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value = prefs.getBool('mafia_sound_enabled') ?? true;
    } catch (_) {}
  }

  Future<void> toggle() async {
    enabled.value = !enabled.value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('mafia_sound_enabled', enabled.value);
    } catch (_) {}
    if (!enabled.value) {
      _scene = '';
      await _music.stop();
      await _effects.stop();
    } else {
      _scene = '';
      await setScene(_requestedScene);
    }
  }

  Future<void> setScene(String? phase) async {
    _requestedScene = phase == 'night' ? 'night' : 'day';
    if (!enabled.value || _scene == _requestedScene) return;
    _scene = _requestedScene;
    try {
      await _music.stop();
      await _music.setReleaseMode(ReleaseMode.loop);
      await _music.play(BytesSource(_scene == 'night' ? _nightTrack() : _dayTrack()), volume: 0);
      for (var step = 1; step <= 8; step++) {
        await Future<void>.delayed(const Duration(milliseconds: 90));
        if (!enabled.value || _scene != _requestedScene) return;
        await _music.setVolume(step / 8 * 0.22);
      }
    } catch (_) {
      // Sound is optional and must never interrupt the game.
    }
  }

  Future<void> playNightKill() => _playEffect(_killEffect(), 0.78);
  Future<void> playVictory(String? winner) =>
      _playEffect(winner == 'mafia' ? _mafiaVictory() : _citizenVictory(), 0.72);

  Future<void> _playEffect(Uint8List bytes, double volume) async {
    if (!enabled.value) return;
    try {
      await _effects.stop();
      await _effects.play(BytesSource(bytes), volume: volume);
    } catch (_) {}
  }

  Uint8List _dayTrack() => _wave(seconds: 12,
      drones: const [73.42, 110, 146.83, 220], droneGain: 0.13, pulse: 0.035);
  Uint8List _nightTrack() => _wave(seconds: 12,
      drones: const [41.20, 55, 82.41, 110, 116.54], droneGain: 0.17,
      melody: const [220, 207.65, 174.61, 155.56, 164.81],
      melodyGain: 0.10, stepSeconds: 2.4, pulse: 0.075);
  Uint8List _killEffect() => _wave(seconds: 1.45, drones: const [48],
      droneGain: 0.10, melody: const [880, 622.25, 415.30],
      melodyGain: 0.58, stepSeconds: 0.34);
  Uint8List _mafiaVictory() => _wave(seconds: 6.8,
      drones: const [36.71, 55, 73.42, 110], droneGain: 0.18,
      melody: const [146.83, 138.59, 110, 103.83, 82.41, 73.42],
      melodyGain: 0.31, stepSeconds: 0.82, pulse: 0.04);
  Uint8List _citizenVictory() => _wave(seconds: 6.2,
      drones: const [130.81, 196, 261.63], droneGain: 0.12,
      melody: const [261.63, 329.63, 392, 523.25, 392, 523.25, 659.25],
      melodyGain: 0.34, stepSeconds: 0.52, pulse: 0.025);

  Uint8List _wave({
    required double seconds,
    required List<double> drones,
    double droneGain = 0.12,
    List<double> melody = const [],
    double melodyGain = 0,
    double stepSeconds = 1,
    double pulse = 0,
  }) {
    const sampleRate = 16000;
    final count = (seconds * sampleRate).round();
    final data = ByteData(44 + count * 2);
    void tag(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        data.setUint8(offset + i, value.codeUnitAt(i));
      }
    }
    tag(0, 'RIFF'); data.setUint32(4, 36 + count * 2, Endian.little);
    tag(8, 'WAVE'); tag(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); data.setUint16(22, 1, Endian.little);
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, sampleRate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little); data.setUint16(34, 16, Endian.little);
    tag(36, 'data'); data.setUint32(40, count * 2, Endian.little);
    for (var i = 0; i < count; i++) {
      final t = i / sampleRate;
      var sample = 0.0;
      for (var j = 0; j < drones.length; j++) {
        final f = drones[j];
        final swell = 1 + pulse * math.sin(2 * math.pi * 0.12 * t + j);
        sample += math.sin(2 * math.pi * f * t + j * 0.31) *
            droneGain * swell / math.sqrt(drones.length);
        sample += math.sin(2 * math.pi * f * 2 * t + j) *
            droneGain * 0.16 / math.sqrt(drones.length);
      }
      if (melody.isNotEmpty) {
        final slot = (t / stepSeconds).floor();
        final local = (t / stepSeconds) - slot;
        final f = melody[slot % melody.length];
        final envelope = math.pow(math.sin(math.pi * local), 0.65).toDouble();
        sample += math.sin(2 * math.pi * f * t) * melodyGain * envelope;
        sample += math.sin(2 * math.pi * f * 2 * t) * melodyGain * envelope * 0.12;
      }
      final fade = seconds > 2
          ? math.min(1.0, math.min((t + 0.05) / 0.5, (seconds - t) / 0.5))
          : math.min(1.0, math.min((t + 0.005) / 0.025, (seconds - t) / 0.12));
      data.setInt16(44 + i * 2,
          (sample * fade).clamp(-0.92, 0.92) * 32767 ~/ 1, Endian.little);
    }
    return data.buffer.asUint8List();
  }
}
