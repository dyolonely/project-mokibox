import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rtmp_broadcaster/rtmp_broadcaster.dart' as rtmp;

import '../data/live_repository.dart';
import '../models/live_stream.dart';

class LiveHostPage extends StatefulWidget {
  const LiveHostPage({required this.repository, required this.accessToken, super.key});
  final LiveRepository repository;
  final String accessToken;
  @override
  State<LiveHostPage> createState() => _LiveHostPageState();
}

class _LiveHostPageState extends State<LiveHostPage> {
  static const int _streamBitrate = 800 * 1024;

  final _title = TextEditingController();
  rtmp.CameraController? _camera;
  LiveCreateData? _created;
  bool _busy = false;
  bool _streaming = false;
  bool _isServerLive = false;
  String? _error;
  Timer? _reconnect;
  Timer? _livePolling;
  String _liveStatus = 'belum dimulai';
  dynamic _lastPluginEvent;
  int _reconnectAttempt = 0;

  @override
  void initState() { super.initState(); _initCamera(); }

  Future<void> _initCamera() async {
    try {
      final cameras = await rtmp.availableCameras();
      if (cameras.isEmpty) throw StateError('Kamera tidak ditemukan.');
      final preferredCamera = cameras.where((item) => item.lensDirection == rtmp.CameraLensDirection.back).firstOrNull ?? cameras.first;
      final camera = rtmp.CameraController(
        preferredCamera,
        rtmp.ResolutionPreset.medium,
        streamingPreset: rtmp.ResolutionPreset.medium,
        enableAudio: true,
      );
      await camera.initialize();
      camera.addListener(_onCameraChanged);
      if (!mounted) { camera.removeListener(_onCameraChanged); await camera.dispose(); return; }
      setState(() { _camera = camera; _error = null; });
    } catch (e) { if (mounted) setState(() => _error = 'Tidak dapat memulai kamera/mikrofon. Pastikan izin CAMERA dan RECORD_AUDIO diberikan: $e'); }
  }

  Uri _buildPublishUri(LiveCreateData created) {
    final base = Uri.parse(created.rtmpUrl);
    return base.replace(queryParameters: {...base.queryParameters, 'token': created.publishToken});
  }

  String _friendlyRtmpError(String? raw, {bool retrying = false}) {
    final detail = raw?.trim() ?? '';
    final lower = detail.toLowerCase();
    if (lower.contains('broken pipe') || lower.contains('epipe') || lower.contains('connection reset') || lower.contains('eof') || lower.contains('timed out')) {
      return retrying
          ? 'Koneksi ke server siaran terputus ($detail). Mencoba menyambungkan kembali…'
          : 'Koneksi ke server siaran terputus ($detail). Periksa kestabilan internet Anda lalu coba lagi.';
    }
    if (lower.contains('auth')) {
      return 'Otorisasi siaran ke server ditolak. Akhiri siaran lalu mulai kembali.';
    }
    if (detail.isNotEmpty) {
      return retrying ? '$detail — mencoba menyambungkan kembali…' : detail;
    }
    return retrying ? 'Koneksi RTMP terputus. Mencoba menyambungkan kembali…' : 'Koneksi RTMP terputus.';
  }

  Future<void> _stopCameraStreaming(rtmp.CameraController? camera) async {
    if (camera == null || camera.value.isInitialized != true) return;
    if (camera.value.isStreamingVideoRtmp == true) {
      try {
        await camera.stopVideoStreaming();
      } catch (_) {}
    }
  }

  void _onCameraChanged() {
    final camera = _camera;
    if (camera == null) return;
    final event = camera.value.event;
    if (event != null && event != _lastPluginEvent) {
      _lastPluginEvent = event;
      debugPrint('[LIVE] plugin event: $event');
      final type = event is Map ? event['eventType']?.toString() : null;
      final message = event is Map ? event['errorDescription']?.toString() : null;
      if (type == 'rtmp_retry') {
        _showConnectionError(_friendlyRtmpError(message, retrying: true));
      } else if (type == 'error' || type == 'rtmp_stopped' || type == 'camera_closing') {
        if (mounted) setState(() => _isServerLive = false);
        _showConnectionError(_friendlyRtmpError(message, retrying: _streaming));
      }
      if (type == 'rtmp_connected') {
        if (mounted) setState(() => _error = null);
        _showStatus('RTMP terhubung.');
      }
      if (type == 'rtmp_stopped' || type == 'camera_closing') _reconnectIfNeeded();
    }
  }

  void _showConnectionError(String message) {
    if (!mounted) return;
    setState(() => _error = message);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Koneksi siaran: $message')));
  }

  void _showStatus(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
  }

  Future<void> _pollLiveness(String id) async {
    _livePolling?.cancel();
    Future<void> poll() async {
      try {
        final stream = await widget.repository.detail(id);
        if (!mounted || _created?.stream.id != id) return;
        setState(() {
          _isServerLive = stream.isLive;
          _liveStatus = stream.isLive ? 'LIVE' : 'OFFLINE';
          if (stream.isLive) _error = null;
        });
        debugPrint('[LIVE] stream_id=$id is_live=${stream.isLive}');
      } catch (e) {
        debugPrint('[LIVE] liveness check failed: $e');
      }
    }
    await poll();
    _livePolling = Timer.periodic(const Duration(seconds: 3), (_) => poll());
  }

  Future<void> _start() async {
    final camera = _camera;
    if (camera == null || camera.value.isInitialized != true || _busy) return;
    if (_title.text.trim().length > 140) { setState(() => _error = 'Judul maksimal 140 karakter.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      final created = await widget.repository.create(title: _title.text.trim(), accessToken: widget.accessToken);
      if (!DateTime.now().isBefore(created.tokenExpiresAt)) throw StateError('Token siaran sudah kedaluwarsa.');
      final publishUri = _buildPublishUri(created);
      final safeUri = publishUri.replace(queryParameters: {'token': 'REDACTED'});
      debugPrint('[LIVE] stream_id=${created.stream.id} publish_url=$safeUri token_expires_at=${created.tokenExpiresAt.toIso8601String()}');
      await camera.startVideoStreaming(publishUri.toString(), bitrate: _streamBitrate);
      if (!mounted) { await _stopCameraStreaming(camera); return; }
      setState(() { _created = created; _streaming = true; _isServerLive = false; _busy = false; _reconnectAttempt = 0; _liveStatus = 'menunggu MediaMTX'; });
      _pollLiveness(created.stream.id);
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.toString().contains('UNAUTHORIZED') || e.toString().contains('401') ? 'Sesi login berakhir. Silakan masuk kembali.' : 'Siaran gagal dimulai. Periksa jaringan dan coba lagi.'; });
    }
  }

  Future<void> _end() async {
    final created = _created;
    if (created == null || _busy) return;
    setState(() { _busy = true; _streaming = false; _isServerLive = false; });
    _reconnect?.cancel();
    _livePolling?.cancel();
    try {
      await _stopCameraStreaming(_camera);
      await widget.repository.stop(created.stream.id, widget.accessToken);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.toString().contains('LIVE_STOP_INCOMPLETE') ? 'Server belum berhasil memutus siaran. Tekan Selesai untuk mencoba lagi.' : 'Siaran berhenti, tetapi penutupan di server gagal. Silakan coba lagi.'; });
    }
  }

  Future<void> _reconnectIfNeeded() async {
    final created = _created;
    final camera = _camera;
    if (!_streaming || created == null || camera == null) return;
    if (!DateTime.now().isBefore(created.tokenExpiresAt)) {
      setState(() => _error = 'Token siaran kedaluwarsa. Akhiri siaran lalu mulai kembali.');
      return;
    }
    _reconnect?.cancel();
    _reconnect = Timer(Duration(seconds: _reconnectAttempt < 4 ? _reconnectAttempt + 2 : 8), () async {
      if (!_streaming || !mounted) return;
      _reconnectAttempt++;
      await _stopCameraStreaming(camera);
      try {
        final uri = _buildPublishUri(created);
        debugPrint('[LIVE] reconnect stream_id=${created.stream.id} publish_url=${uri.replace(queryParameters: {'token': 'REDACTED'})}');
        await camera.startVideoStreaming(uri.toString(), bitrate: _streamBitrate);
      } catch (_) { _reconnectIfNeeded(); }
    });
  }

  @override
  void dispose() {
    _reconnect?.cancel();
    _livePolling?.cancel();
    _title.dispose();
    final camera = _camera;
    if (camera != null) {
      camera.removeListener(_onCameraChanged);
      unawaited(_stopCameraStreaming(camera).whenComplete(camera.dispose));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_streaming && !_busy,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _streaming && !_busy) {
        _end();
      }
    },
    child: Scaffold(backgroundColor: Colors.black, appBar: AppBar(title: const Text('Go Live'), backgroundColor: Colors.black),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(18), children: [
      Container(height: 420, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: const Color(0xFF151515), borderRadius: BorderRadius.circular(18)),
        child: _camera?.value.isInitialized == true ? rtmp.CameraPreview(_camera!) : const Center(child: CircularProgressIndicator(color: Color(0xFFC6F432)))),
      const SizedBox(height: 20),
      TextField(controller: _title, maxLength: 140, enabled: !_streaming, decoration: const InputDecoration(labelText: 'Judul siaran', hintText: 'Sedang apa hari ini?')),
      if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent))),
      const SizedBox(height: 10),
      FilledButton.icon(onPressed: _busy ? null : (_streaming ? _end : _start), icon: Icon(_streaming ? Icons.stop_circle : Icons.wifi_tethering), label: Text(_busy ? 'Memproses…' : (_streaming ? 'Selesai' : 'Mulai siaran'))),
      if (_created != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text('Debug: stream ${_created!.stream.id} • is_live: $_liveStatus', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70))),
      if (_streaming) Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Text(
          _isServerLive
              ? 'Anda sedang Live. Jaga aplikasi tetap terbuka agar siaran berlanjut.'
              : 'Menghubungkan siaran ke server… Pastikan koneksi internet stabil.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
      ),
    ]))),
  );
}
