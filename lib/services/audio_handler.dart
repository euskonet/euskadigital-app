import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

import 'car_library.dart';
import 'player_service.dart';

/// Conecta el reproductor de la app con el sistema: notificación, pantalla
/// de bloqueo, auriculares y Android Auto (navegar y elegir qué escuchar).
class EuskaAudioHandler extends BaseAudioHandler {
  EuskaAudioHandler(this._player, this._library) {
    final p = _player.player;
    p.playbackEventStream.listen((_) => _broadcast(), onError: (Object _, StackTrace _) => _broadcast());
    p.playingStream.listen((_) => _broadcast());
    p.speedStream.listen((_) => _broadcast());
    p.durationStream.listen((_) => _updateItem());
    _player.addListener(_updateItem);
  }

  final PlayerService _player;
  final CarLibrary _library;
  String? _itemKey;

  // ------------------------------------------------------------- controles

  @override
  Future<void> play() async {
    if (_player.current == null) return _player.playLive();
    if (!_player.playing) await _player.togglePlay();
  }

  @override
  Future<void> pause() async {
    if (_player.playing) await _player.togglePlay();
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> fastForward() => _player.skip(const Duration(seconds: 30));

  @override
  Future<void> rewind() => _player.skip(const Duration(seconds: -15));

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  // ----------------------------------------------------------- Android Auto

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId, [Map<String, dynamic>? options]) =>
      _library.children(parentMediaId);

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async {
    if (mediaId == CarLibrary.liveId) return _library.liveItem();
    final e = _library.episodeFor(mediaId);
    return e == null ? null : _library.episodeItem(e);
  }

  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) async {
    if (mediaId == CarLibrary.liveId) {
      if (_player.isLiveActive && _player.playing) return;
      return _player.playLive(restart: true);
    }
    final e = _library.episodeFor(mediaId);
    if (e == null) return;
    if (_player.isCurrent(e.id)) return play();
    await _player.playEpisode(e);
  }

  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) async {
    // Sin descargar nada, con lo que ya hay; si no se encuentra, el directo.
    final e = _library.search(query);
    if (e == null) return playFromMediaId(CarLibrary.liveId);
    await _player.playEpisode(e);
  }

  @override
  Future<List<MediaItem>> search(String query, [Map<String, dynamic>? extras]) async {
    final e = _library.search(query);
    return [if (e != null) _library.episodeItem(e), _library.liveItem()];
  }

  // ---------------------------------------------------------------- estado

  void _updateItem() {
    final now = _player.current;
    if (now == null) {
      if (_itemKey != null) {
        _itemKey = null;
        mediaItem.add(null);
      }
      return;
    }
    final duration = now.isLive ? null : (_player.duration ?? now.episode?.duration);
    final key = '${now.id}|${duration?.inSeconds}';
    if (key == _itemKey) return;
    _itemKey = key;
    mediaItem.add(
      now.isLive
          ? _library.liveItem()
          : MediaItem(
              id: CarLibrary.episodeMediaId(now.episode!),
              title: now.title,
              album: now.subtitle,
              artist: _library.config.name,
              artUri: now.imageUrl == null ? null : Uri.tryParse(now.imageUrl!),
              duration: duration,
            ),
    );
    _broadcast();
  }

  void _broadcast() {
    final p = _player.player;
    final live = _player.isLiveActive;
    final playing = p.playing;
    playbackState.add(
      PlaybackState(
        controls: live
            ? [playing ? MediaControl.pause : MediaControl.play, MediaControl.stop]
            : [MediaControl.rewind, playing ? MediaControl.pause : MediaControl.play, MediaControl.fastForward],
        systemActions: {
          if (!live) ...{MediaAction.seek, MediaAction.seekForward, MediaAction.seekBackward},
          MediaAction.playFromMediaId,
          MediaAction.playFromSearch,
        },
        androidCompactActionIndices: live ? const [0] : const [0, 1, 2],
        processingState: _player.current == null
            ? AudioProcessingState.idle
            : _player.error != null && !playing
            ? AudioProcessingState.error
            : switch (p.processingState) {
                ProcessingState.idle => AudioProcessingState.idle,
                ProcessingState.loading => AudioProcessingState.loading,
                ProcessingState.buffering => AudioProcessingState.buffering,
                ProcessingState.ready => AudioProcessingState.ready,
                ProcessingState.completed => AudioProcessingState.completed,
              },
        playing: playing,
        updatePosition: p.position,
        bufferedPosition: p.bufferedPosition,
        speed: p.speed,
        errorMessage: playing ? null : _player.error,
      ),
    );
  }
}
