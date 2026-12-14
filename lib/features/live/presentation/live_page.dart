import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/live_repository.dart';
import '../models/live_stream.dart';
import 'live_host_page.dart';

class LivePage extends StatefulWidget {
  const LivePage({required this.repository, required this.accessToken, super.key});
  final LiveRepository repository;
  final String? accessToken;

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  List<LiveStream> _streams = [];
  bool _loading = true;
  bool _includeEnded = false;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final streams = await widget.repository.list(includeEnded: _includeEnded);
      if (mounted) setState(() { _streams = streams; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(title: const Text('Live'), backgroundColor: Colors.black,
      actions: [TextButton(onPressed: () => setState(() { _includeEnded = !_includeEnded; _load(); }),
        child: Text(_includeEnded ? 'Sembunyikan replay' : 'Replay'))]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: widget.accessToken == null ? null : () async {
        await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => LiveHostPage(repository: widget.repository, accessToken: widget.accessToken!),
        ));
        if (mounted) _load();
      },
      icon: const Icon(Icons.videocam), label: const Text('Go Live')),
    body: _loading && _streams.isEmpty
      ? const Center(child: CircularProgressIndicator())
      : _error != null && _streams.isEmpty
        ? _Message(icon: Icons.cloud_off, title: 'Live gagal dimuat', message: _friendly(_error!), onRetry: _load)
        : _streams.isEmpty
          ? RefreshIndicator(onRefresh: _load, child: ListView(children: const [SizedBox(height: 180), _Message(icon: Icons.wifi_tethering, title: 'Belum ada live', message: 'Tarik untuk memuat ulang.')]))
          : RefreshIndicator(onRefresh: _load, child: ListView.builder(padding: const EdgeInsets.all(14), itemCount: _streams.length,
              itemBuilder: (context, index) => _StreamCard(stream: _streams[index], onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => LiveViewerPage(repository: widget.repository, stream: _streams[index])))))),
  );
}

class _StreamCard extends StatelessWidget {
  const _StreamCard({required this.stream, required this.onTap});
  final LiveStream stream;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(color: const Color(0xFF151515), margin: const EdgeInsets.only(bottom: 12), child: ListTile(
    onTap: onTap, leading: const CircleAvatar(backgroundColor: Color(0xFF292929), child: Icon(Icons.person, color: Colors.white70)),
    title: Text(stream.title.isEmpty ? 'Siaran langsung' : stream.title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(stream.displayName ?? (stream.username == null ? 'MokiBox' : '@${stream.username}')),
    trailing: stream.isLive ? const _LiveBadge() : const Icon(Icons.play_circle_outline, color: Colors.white54),
  ));
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(5)), child: const Text('LIVE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11)));
}

class LiveViewerPage extends StatefulWidget {
  const LiveViewerPage({required this.repository, required this.stream, super.key});
  final LiveRepository repository;
  final LiveStream stream;
  @override
  State<LiveViewerPage> createState() => _LiveViewerPageState();
}

class _LiveViewerPageState extends State<LiveViewerPage> {
  VideoPlayerController? _player;
  Timer? _retry;
  bool _busy = true;
  String? _message;
  int _attempt = 0;

  @override
  void initState() { super.initState(); _connect(); }

  Future<void> _connect() async {
    if (!mounted) return;
    setState(() { _busy = true; _message = null; });
    VideoPlayerController? next;
    try {
      final stream = await widget.repository.detail(widget.stream.id);
      if (!stream.isLive) { _scheduleRetry('Siaran belum dimulai atau sudah berakhir.'); return; }
      final url = stream.hlsUrl;
      if (url == null || url.isEmpty) { _scheduleRetry('Menunggu URL pemutaran siaran…'); return; }
      next = VideoPlayerController.networkUrl(Uri.parse(url), formatHint: VideoFormat.hls);
      await next.initialize();
      if (!mounted) { await next.dispose(); return; }
      await _player?.dispose();
      _player = next;
      next.addListener(_onPlayerChanged);
      await next.play();
      setState(() { _busy = false; _attempt = 0; });
    } catch (_) {
      await next?.dispose();
      _scheduleRetry('Koneksi terputus. Mencoba menyambungkan kembali…');
    }
  }

  void _onPlayerChanged() {
    if (_player?.value.hasError == true) _scheduleRetry('Koneksi terputus. Mencoba menyambungkan kembali…');
  }

  void _scheduleRetry(String message) {
    if (!mounted) return;
    setState(() { _busy = false; _message = message; });
    _retry?.cancel();
    _retry = Timer(Duration(seconds: _attempt < 4 ? _attempt + 2 : 8), () { _attempt++; _connect(); });
  }

  @override
  void dispose() { _retry?.cancel(); _player?.removeListener(_onPlayerChanged); _player?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(backgroundColor: Colors.black, appBar: AppBar(title: Text(widget.stream.title), backgroundColor: Colors.black),
    body: Center(child: _player?.value.isInitialized == true ? AspectRatio(aspectRatio: _player!.value.aspectRatio, child: VideoPlayer(_player!)) : Column(mainAxisSize: MainAxisSize.min, children: [if (_busy) const CircularProgressIndicator(color: Color(0xFFC6F432)), const SizedBox(height: 12), Text(_message ?? 'Menghubungkan ke siaran…', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70))])));
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.message, this.onRetry});
  final IconData icon; final String title; final String message; final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 52, color: Colors.white38), const SizedBox(height: 12), Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)), const SizedBox(height: 8), Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)), if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Coba lagi'))])));
}

String _friendly(String raw) {
  if (raw.contains('UNAUTHORIZED') || raw.contains('401')) return 'Sesi login berakhir. Silakan masuk kembali.';
  if (raw.contains('RATE_LIMITED') || raw.contains('429')) return 'Terlalu banyak permintaan. Silakan coba lagi nanti.';
  return 'Koneksi ke layanan Live bermasalah. Periksa jaringan lalu coba lagi.';
}
