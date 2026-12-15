import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/api_client.dart';
import '../services/upload_service.dart';
import 'ui.dart';

/// Voice notes on tickets.
///  - Recorded as AAC, mono, 32 kbps: about 0.24 MB per minute. Max 2 minutes.
///  - Uploaded to Cloudinary ('voice' folder).
///  - Deleted 7 days after someone other than the sender first plays it, or
///    straight away if the ticket is moved to the trash (done by the server).

const maxVoiceSeconds = 120;

String _mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// The 🎤 button. Hold to record, release to send, slide left to cancel.
/// [onRecorded] gets the uploaded note: {url, type: 'audio', duration, name}.
class VoiceRecordButton extends StatefulWidget {
  const VoiceRecordButton({super.key, required this.onRecorded, this.size = 24});
  final Future<void> Function(Map<String, dynamic> attachment) onRecorded;
  final double size;

  @override
  State<VoiceRecordButton> createState() => _VoiceRecordButtonState();
}

class _VoiceRecordButtonState extends State<VoiceRecordButton> {
  final _recorder = AudioRecorder();
  OverlayEntry? _overlay;
  Timer? _ticker;
  DateTime? _startedAt;
  bool _recording = false;
  bool _cancelled = false;
  bool _uploading = false;
  final _elapsed = ValueNotifier<Duration>(Duration.zero);
  final _cancelHint = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _ticker?.cancel();
    _removeOverlay();
    _recorder.dispose();
    _elapsed.dispose();
    _cancelHint.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_recording || _uploading) return;
    if (!await _recorder.hasPermission()) {
      if (mounted) showMessage(context, 'Allow the microphone to record voice notes (Settings → Apps → Kreedum CRM → Permissions).');
      return;
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000, sampleRate: 16000, numChannels: 1, noiseSuppress: true),
      path: path,
    );
    HapticFeedback.mediumImpact();
    _startedAt = DateTime.now();
    _cancelled = false;
    _cancelHint.value = false;
    _elapsed.value = Duration.zero;
    setState(() => _recording = true);
    _showOverlay();
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      _elapsed.value = DateTime.now().difference(_startedAt!);
      if (_elapsed.value.inSeconds >= maxVoiceSeconds) _stop(); // 2-minute limit
    });
  }

  Future<void> _stop() async {
    if (!_recording) return;
    _ticker?.cancel();
    _removeOverlay();
    setState(() => _recording = false);
    final took = DateTime.now().difference(_startedAt!);
    if (_cancelled || took.inMilliseconds < 800) {
      await _recorder.cancel(); // also deletes the file
      if (!_cancelled && mounted) showMessage(context, 'Hold the 🎤 button while you speak');
      return;
    }
    final path = await _recorder.stop();
    if (path == null) return;
    setState(() => _uploading = true);
    try {
      final url = await UploadService.uploadFile(path, purpose: 'voice', filename: 'voice.m4a');
      await widget.onRecorded({'url': url, 'type': 'audio', 'name': 'Voice note', 'duration': took.inMilliseconds / 1000.0});
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      try {
        File(path).deleteSync();
      } catch (_) {}
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _showOverlay() {
    _overlay = OverlayEntry(
      builder: (ctx) => Positioned(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(ctx).viewInsets.bottom + 90,
        child: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(16),
          color: Theme.of(ctx).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: ValueListenableBuilder<bool>(
              valueListenable: _cancelHint,
              builder: (_, cancel, __) => Row(children: [
                Icon(cancel ? Icons.delete_outline : Icons.fiber_manual_record, color: Colors.red),
                const SizedBox(width: 10),
                ValueListenableBuilder<Duration>(
                  valueListenable: _elapsed,
                  builder: (_, d, __) => Text('${_mmss(d)} / ${_mmss(const Duration(seconds: maxVoiceSeconds))}',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                ),
                const Spacer(),
                Text(cancel ? 'Release to cancel' : '◀ Slide left to cancel', style: TextStyle(color: cancel ? Colors.red : null)),
              ]),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(_overlay!);
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_uploading) {
      return const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)));
    }
    return Tooltip(
      message: 'Hold to record a voice note',
      child: GestureDetector(
        onLongPressStart: (_) => _start(),
        onLongPressMoveUpdate: (d) {
          final cancel = d.offsetFromOrigin.dx < -80;
          _cancelled = cancel;
          _cancelHint.value = cancel;
        },
        onLongPressEnd: (_) => _stop(),
        onTap: () => showMessage(context, 'Hold the 🎤 button while you speak, release to send'),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.all(_recording ? 14 : 10),
          decoration: BoxDecoration(shape: BoxShape.circle, color: _recording ? Colors.red : Colors.transparent),
          child: Icon(Icons.mic, size: widget.size, color: _recording ? Colors.white : theme.colorScheme.primary),
        ),
      ),
    );
  }
}

/// Plays one voice note. The first time someone other than the sender plays it,
/// the server starts its 7-day countdown.
class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({super.key, required this.attachment, this.ticketId, this.onRemove});
  final Map<String, dynamic> attachment; // {url, duration, deletedAt?}
  final String? ticketId; // to report "heard" (null while composing)
  final VoidCallback? onRemove;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer> {
  AudioPlayer? _player;
  PlayerState _state = PlayerState.stopped;
  Duration _pos = Duration.zero;
  Duration? _total;
  bool _reported = false;
  final List<StreamSubscription> _subs = [];

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  Duration get _length {
    if (_total != null && _total! > Duration.zero) return _total!;
    final d = (widget.attachment['duration'] as num?)?.toDouble() ?? 0;
    return Duration(milliseconds: (d * 1000).round());
  }

  Future<void> _toggle() async {
    final url = widget.attachment['url'] as String?;
    if (url == null) return;
    if (_player == null) {
      final p = AudioPlayer();
      _player = p;
      _subs.add(p.onPlayerStateChanged.listen((s) {
        if (mounted) setState(() => _state = s);
      }));
      _subs.add(p.onPositionChanged.listen((d) {
        if (mounted) setState(() => _pos = d);
      }));
      _subs.add(p.onDurationChanged.listen((d) {
        if (mounted) setState(() => _total = d);
      }));
      _subs.add(p.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _pos = Duration.zero);
      }));
    }
    if (_state == PlayerState.playing) {
      await _player!.pause();
      return;
    }
    try {
      if (_state == PlayerState.paused) {
        await _player!.resume();
      } else {
        await _player!.play(UrlSource(url));
      }
    } catch (_) {
      if (mounted) showMessage(context, 'Could not play the voice note. Check the internet and try again.');
      return;
    }
    if (!_reported && widget.ticketId != null) {
      _reported = true;
      ApiClient.instance.post('/tickets/${widget.ticketId}/voice-heard', {'url': url}).ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = widget.attachment;
    if (a['url'] == null || a['deletedAt'] != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.mic_off_outlined, size: 18, color: theme.colorScheme.outline),
          const SizedBox(width: 6),
          Text('Voice note expired', style: TextStyle(color: theme.colorScheme.outline)),
        ]),
      );
    }
    final total = _length;
    final progress = total.inMilliseconds == 0 ? 0.0 : (_pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    final playing = _state == PlayerState.playing;
    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.fromLTRB(4, 2, 12, 2),
      decoration: BoxDecoration(color: theme.colorScheme.primaryContainer.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(24)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill, size: 34, color: theme.colorScheme.primary),
          onPressed: _toggle,
        ),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: progress, minHeight: 4)),
            const SizedBox(height: 4),
            Text(playing || _pos > Duration.zero ? '${_mmss(_pos)} / ${_mmss(total)}' : '🎤 ${_mmss(total)}', style: theme.textTheme.bodySmall),
          ]),
        ),
        if (widget.onRemove != null) IconButton(icon: const Icon(Icons.close, size: 18), onPressed: widget.onRemove),
      ]),
    );
  }
}
