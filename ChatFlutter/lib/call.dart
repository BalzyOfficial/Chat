import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

/// Sinyal WebRTC lewat Supabase Realtime Broadcast.
class Signal {
  static final events = StreamController<(String, Map<String, dynamic>)>.broadcast();
  static RealtimeChannel? _inbox;
  static String me = '';
  static bool busy = false;

  static void listen(String uid) {
    me = uid;
    var ch = Supabase.instance.client.channel('u_$uid');
    for (final e in ['offer', 'answer', 'end']) {
      ch = ch.onBroadcast(event: e, callback: (p) {
        if (e == 'offer') {
          if (busy) {
            send(p['from'], 'end', {'id': p['id']});
            return;
          }
          nav.currentState?.push(MaterialPageRoute(
              builder: (_) => CallPage(peer: p['from'], peerName: p['name'],
                  myName: '', video: p['video'], offer: p)));
        }
        events.add((e, p));
      });
    }
    _inbox = ch..subscribe();
  }

  static void stop() {
    if (_inbox != null) Supabase.instance.client.removeChannel(_inbox!);
  }

  static Future<void> send(String to, String event, Map<String, dynamic> data) async {
    final sb = Supabase.instance.client;
    final ch = sb.channel('u_$to');
    final ready = Completer<void>();
    ch.subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed && !ready.isCompleted) ready.complete();
    });
    try {
      await ready.future.timeout(const Duration(seconds: 10));
      await ch.sendBroadcastMessage(event: event, payload: data);
    } finally {
      await sb.removeChannel(ch);
    }
  }
}

class CallPage extends StatefulWidget {
  final String peer, peerName, myName;
  final bool video;
  final Map<String, dynamic>? offer;
  const CallPage({super.key, required this.peer, required this.peerName, required this.myName,
      required this.video, this.offer});
  @override
  State<CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<CallPage> {
  final local = RTCVideoRenderer(), remote = RTCVideoRenderer();
  late final String id = widget.offer?['id'] ?? DateTime.now().microsecondsSinceEpoch.toString();
  RTCPeerConnection? pc;
  MediaStream? media;
  StreamSubscription? sub;
  late String status = widget.offer == null ? 'Memanggil...' : 'Panggilan masuk';
  bool accepted = false, ready = false;

  @override
  void initState() {
    super.initState();
    Signal.busy = true;
    sub = Signal.events.stream.listen((e) async {
      final (type, p) = e;
      if (p['id'] != id) return;
      if (type == 'end') close(notify: false);
      if (type == 'answer') {
        await pc?.setRemoteDescription(RTCSessionDescription(p['sdp'], 'answer'));
        if (mounted) setState(() => status = 'Tersambung');
      }
    });
    init();
  }

  Future<void> init() async {
    await local.initialize();
    await remote.initialize();
    ready = true;
    if (widget.offer == null) await start();
  }

  Future<void> start() async {
    setState(() => accepted = true);
    try {
      media = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': widget.video});
      local.srcObject = media;
      const turn = String.fromEnvironment('TURN_URL');
      pc = await createPeerConnection({
        'sdpSemantics': 'unified-plan',
        'iceServers': [
          {'urls': 'stun:stun.l.google.com:19302'},
          if (turn.isNotEmpty)
            {'urls': turn, 'username': const String.fromEnvironment('TURN_USER'),
             'credential': const String.fromEnvironment('TURN_PASS')},
        ],
      });
      final gathered = Completer<void>();
      pc!.onIceGatheringState = (s) {
        if (s == RTCIceGatheringState.RTCIceGatheringStateComplete && !gathered.isCompleted) gathered.complete();
      };
      pc!.onTrack = (e) {
        if (mounted) setState(() => remote.srcObject = e.streams.first);
      };
      for (final t in media!.getTracks()) {
        await pc!.addTrack(t, media!);
      }
      final offer = widget.offer;
      if (offer != null) await pc!.setRemoteDescription(RTCSessionDescription(offer['sdp'], 'offer'));
      await pc!.setLocalDescription(offer == null ? await pc!.createOffer() : await pc!.createAnswer());
      await gathered.future.timeout(const Duration(seconds: 3), onTimeout: () {});
      if (!mounted) return;
      final sdp = (await pc!.getLocalDescription())!.sdp;
      await Signal.send(widget.peer, offer == null ? 'offer' : 'answer',
          {'id': id, 'sdp': sdp, 'from': Signal.me, 'name': widget.myName, 'video': widget.video});
      if (mounted && offer != null) setState(() => status = 'Tersambung');
    } catch (e) {
      if (mounted) setState(() => status = 'Gagal: $e');
    }
  }

  void close({bool notify = true}) {
    if (notify) Signal.send(widget.peer, 'end', {'id': id});
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    Signal.busy = false;
    sub?.cancel();
    media?.getTracks().forEach((t) => t.stop());
    media?.dispose();
    pc?.close();
    local.dispose();
    remote.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(children: [
            if (ready && widget.video) Positioned.fill(child: RTCVideoView(remote)),
            if (ready && widget.video)
              Positioned(right: 16, top: 48, width: 110, height: 150, child: RTCVideoView(local, mirror: true)),
            Center(child: Text('${widget.peerName}\n$status', textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 22))),
            Positioned(
              bottom: 48, left: 0, right: 0,
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                if (!accepted && widget.offer != null)
                  FloatingActionButton(heroTag: 'ok', backgroundColor: green,
                      onPressed: ready ? start : null, child: const Icon(Icons.call, color: Colors.white)),
                FloatingActionButton(heroTag: 'no', backgroundColor: Colors.red,
                    onPressed: close, child: const Icon(Icons.call_end, color: Colors.white)),
              ]),
            ),
          ]),
        ),
      );
}
