import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:video_player/video_player.dart';
import 'chat.dart';
import 'main.dart';

final statusRef = FirebaseFirestore.instance.collection('statuses');

class StatusTab extends StatelessWidget {
  final String me, myName;
  const StatusTab({super.key, required this.me, required this.myName});

  Future<void> add(BuildContext context, String kind) async {
    final messenger = ScaffoldMessenger.of(context);
    XFile? f;
    if (kind == 'foto') f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 70);
    if (kind == 'video') f = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (kind != 'teks' && f == null) return;
    if (!context.mounted) return;
    final c = TextEditingController();
    final text = await showDialog<String>(context: context, builder: (d) => AlertDialog(
          title: Text(kind == 'teks' ? 'Status baru' : 'Keterangan'),
          content: TextField(controller: c, maxLength: 140),
          actions: [TextButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Kirim'))],
        ));
    if (text == null || (kind == 'teks' && text.isEmpty)) return;
    try {
      String? url;
      if (f != null) {
        messenger.showSnackBar(const SnackBar(content: Text('Mengunggah...')));
        final path = '$me/${DateTime.now().microsecondsSinceEpoch}.${kind == 'video' ? 'mp4' : 'jpg'}';
        final bucket = Supabase.instance.client.storage.from('chat-status');
        await bucket.upload(path, File(f.path),
            fileOptions: FileOptions(contentType: kind == 'video' ? 'video/mp4' : 'image/jpeg'));
        url = bucket.getPublicUrl(path);
      }
      await statusRef.add({'uid': me, 'name': myName, 'text': text, 'url': url, 'video': kind == 'video',
          'at': Timestamp.now(), 'likes': [], 'viewers': {}});
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Gagal (video maks 20 MB): $e')));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: statusRef
            .where('at', isGreaterThan: Timestamp.fromDate(DateTime.now().subtract(const Duration(hours: 24))))
            .orderBy('at', descending: true).snapshots(),
        builder: (_, s) {
          if (s.hasError) return Center(child: Text('${s.error}'));
          return ListView(children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final (kind, icon) in [('teks', Icons.edit), ('foto', Icons.photo), ('video', Icons.videocam)])
                TextButton.icon(onPressed: () => add(context, kind), icon: Icon(icon), label: Text(kind)),
            ]),
            for (final d in s.data?.docs ?? [])
              ListTile(
                leading: CircleAvatar(radius: 27, backgroundColor: green, child: avatar('${d['name']}')),
                title: Text(d['uid'] == me ? 'Status saya' : '${d['name']}'),
                subtitle: Text('${clock(timeOf(d.data()))}  ${d['url'] == null ? d['text'] : d['video'] ? '🎥 Video' : '📷 Foto'}',
                    maxLines: 1),
                onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => StatusView(doc: d.reference, me: me, myName: myName))),
              ),
          ]);
        },
      );
}

class StatusView extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> doc;
  final String me, myName;
  const StatusView({super.key, required this.doc, required this.me, required this.myName});
  @override
  State<StatusView> createState() => _StatusViewState();
}

class _StatusViewState extends State<StatusView> {
  final input = TextEditingController();
  late final status = widget.doc.snapshots();
  late final comments = widget.doc.collection('comments').orderBy('at').snapshots();
  VideoPlayerController? video;

  @override
  void initState() {
    super.initState();
    open();
  }

  Future<void> open() async {
    final d = (await widget.doc.get()).data();
    if (d == null || !mounted) return;
    if (d['uid'] != widget.me) widget.doc.update({'viewers.${widget.me}': widget.myName});
    if (d['video'] == true) {
      video = VideoPlayerController.networkUrl(Uri.parse(d['url']));
      await video!.initialize();
      if (!mounted) return;
      video!..setLooping(true)..play();
      setState(() {});
    }
  }

  @override
  void dispose() {
    video?.dispose();
    super.dispose();
  }

  void comment() {
    final t = input.text.trim();
    if (t.isEmpty) return;
    input.clear();
    widget.doc.collection('comments').add({'uid': widget.me, 'name': widget.myName, 'text': t, 'at': Timestamp.now()});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Status')),
        body: SafeArea(child: StreamBuilder(stream: status, builder: (_, s) {
          final d = s.data?.data();
          if (d == null) return const Center(child: CircularProgressIndicator());
          final likes = List.from(d['likes'] ?? []);
          final viewers = Map.from(d['viewers'] ?? {});
          final liked = likes.contains(widget.me);
          final mine = d['uid'] == widget.me;
          return Column(children: [
            Expanded(child: ListView(children: [
              if (d['video'] == true)
                video?.value.isInitialized == true
                    ? SizedBox(height: 420, child: Center(child: AspectRatio(
                        aspectRatio: video!.value.aspectRatio, child: VideoPlayer(video!))))
                    : const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
              else if (d['url'] != null)
                Image.network(d['url'], height: 420),
              Padding(padding: const EdgeInsets.all(16), child: Text('${d['text']}', style: const TextStyle(fontSize: 20))),
              Row(children: [
                IconButton(icon: Icon(liked ? Icons.favorite : Icons.favorite_border, color: Colors.red),
                    onPressed: () => widget.doc.update(
                        {'likes': liked ? FieldValue.arrayRemove([widget.me]) : FieldValue.arrayUnion([widget.me])})),
                Text('${likes.length} suka'),
                const Spacer(),
                if (mine)
                  IconButton(icon: const Icon(Icons.delete), onPressed: () {
                    widget.doc.delete();
                    Navigator.pop(context);
                  }),
              ]),
              if (mine)
                ExpansionTile(leading: const Icon(Icons.visibility), title: Text('Dilihat ${viewers.length}'), children: [
                  for (final e in viewers.entries)
                    ListTile(title: Text('${e.value}'),
                        trailing: likes.contains(e.key) ? const Icon(Icons.favorite, color: Colors.red) : null),
                ]),
              StreamBuilder(stream: comments, builder: (_, c) => Column(children: [
                    for (final m in c.data?.docs ?? [])
                      ListTile(dense: true, leading: avatar('${m['name']}', 16),
                          title: Text('${m['name']}'), subtitle: Text('${m['text']}')),
                  ])),
            ])),
            Row(children: [
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: input, decoration: const InputDecoration(hintText: 'Tulis komentar'))),
              IconButton(icon: const Icon(Icons.send), onPressed: comment),
            ]),
          ]);
        })),
      );
}
