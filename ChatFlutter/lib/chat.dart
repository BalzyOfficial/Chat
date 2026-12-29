import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'call.dart';
import 'main.dart';

CollectionReference<Map<String, dynamic>> chatRef(String a, String b) => FirebaseFirestore.instance
    .collection('chats').doc(([a, b]..sort()).join('_')).collection('messages');
DateTime timeOf(Map<String, dynamic> m) => (m['at'] as Timestamp?)?.toDate() ?? DateTime.now();
String clock(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
String preview(Map<String, dynamic> m) => m['img'] != null ? '📷 Foto' : '${m['text'] ?? ''}';
Widget avatar(String n, [double r = 24]) => CircleAvatar(radius: r, backgroundColor: const Color(0xFF19B36B),
    child: Text(n[0].toUpperCase(), style: TextStyle(color: Colors.white, fontSize: r * .8)));

class ChatPage extends StatefulWidget {
  final String me, myName, peer, peerName;
  const ChatPage({super.key, required this.me, required this.myName, required this.peer, required this.peerName});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  late final messages = chatRef(widget.me, widget.peer);
  late final stream = messages.orderBy('at', descending: true).limit(100).snapshots(includeMetadataChanges: true);
  bool emoji = false;
  String? reply;
  late final StreamSubscription reader;

  @override
  void initState() {
    super.initState();
    reader = messages.orderBy('at', descending: true).limit(100).snapshots().listen((s) {
      for (final d in s.docs) {
        if (d['from'] != widget.me && d.data()['read'] != true) d.reference.update({'read': true});
      }
    });
  }

  @override
  void dispose() {
    reader.cancel();
    super.dispose();
  }

  void send({String? img}) {
    final t = input.text.trim();
    if (t.isEmpty && img == null) return;
    if (img == null) input.clear();
    messages.add({'from': widget.me, 'text': img == null ? t : '', 'at': FieldValue.serverTimestamp(),
        if (img != null) 'img': img, if (reply != null) 'reply': reply});
    setState(() => reply = null);
  }

  Future<void> photo(ImageSource source) async {
    final f = await ImagePicker().pickImage(source: source, maxWidth: 800, maxHeight: 800, imageQuality: 50);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (mounted && bytes.length < 700000) send(img: base64Encode(bytes));
  }

  void call(bool video) => Navigator.push(context, MaterialPageRoute(builder: (_) => CallPage(
      peer: widget.peer, peerName: widget.peerName, myName: widget.myName, video: video, me: widget.me)));

  void menu(Map<String, dynamic> m, DocumentReference ref) => showModalBottomSheet(context: context, builder: (s) => SafeArea(
        child: Wrap(children: [
          if (m['from'] == widget.me)
            ListTile(leading: const Icon(Icons.delete), title: const Text('Hapus untuk semua'), onTap: () {
              ref.delete();
              Navigator.pop(s);
            }),
          ListTile(leading: const Icon(Icons.reply), title: const Text('Balas'), onTap: () {
            Navigator.pop(s);
            setState(() => reply = preview(m));
          }),
          ListTile(leading: const Icon(Icons.copy), title: const Text('Salin'), onTap: () {
            Clipboard.setData(ClipboardData(text: preview(m)));
            Navigator.pop(s);
          }),
        ]),
      ));

  Widget bubble(Map<String, dynamic> m, bool pending, DocumentReference ref) {
    final mine = m['from'] == widget.me;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => menu(m, ref),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(maxWidth: 290),
          decoration: BoxDecoration(color: mine ? const Color(0xFFD9FDD3) : Colors.white,
              borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (m['reply'] != null)
              Container(padding: const EdgeInsets.all(6), color: Colors.black12,
                  child: Text('${m['reply']}', maxLines: 2, style: const TextStyle(color: Colors.black54))),
            if (m['img'] != null)
              Image.memory(base64Decode(m['img']), gaplessPlayback: true)
            else
              Text('${m['text']}', style: const TextStyle(color: Colors.black, fontSize: 16)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(clock(timeOf(m)), style: const TextStyle(color: Colors.black45, fontSize: 11)),
              if (mine) Icon(pending ? Icons.access_time : m['read'] == true ? Icons.done_all : Icons.check,
                  size: 14, color: m['read'] == true ? Colors.blue : Colors.black45),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFEFE7DE),
        appBar: AppBar(titleSpacing: 0,
          title: Row(children: [avatar(widget.peerName, 18), const SizedBox(width: 10), Expanded(child: Text(widget.peerName))]),
          actions: [
            IconButton(icon: const Icon(Icons.videocam), onPressed: () => call(true)),
            IconButton(icon: const Icon(Icons.call), onPressed: () => call(false)),
          ]),
        body: SafeArea(
          child: Column(children: [
            Expanded(child: StreamBuilder(stream: stream, builder: (_, s) {
              if (s.hasError) return Center(child: Text('${s.error}'));
              final docs = s.data?.docs ?? [];
              return ListView.builder(reverse: true, itemCount: docs.length,
                  itemBuilder: (_, i) => bubble(docs[i].data(), docs[i].metadata.hasPendingWrites, docs[i].reference));
            })),
            if (reply != null)
              ListTile(tileColor: Colors.white, textColor: Colors.black, leading: const Icon(Icons.reply),
                  title: Text(reply!, maxLines: 1),
                  trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => reply = null))),
            Padding(
              padding: const EdgeInsets.all(6),
              child: Row(children: [
                Expanded(child: TextField(
                  controller: input, minLines: 1, maxLines: 4,
                  style: const TextStyle(color: Colors.black),
                  decoration: InputDecoration(
                    filled: true, fillColor: Colors.white, hintText: 'Ketik pesan',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                    prefixIcon: IconButton(icon: const Icon(Icons.emoji_emotions_outlined), onPressed: () {
                      FocusScope.of(context).unfocus();
                      setState(() => emoji = !emoji);
                    }),
                    suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(icon: const Icon(Icons.attach_file), onPressed: () => photo(ImageSource.gallery)),
                      IconButton(icon: const Icon(Icons.camera_alt), onPressed: () => photo(ImageSource.camera)),
                    ]),
                  ),
                )),
                const SizedBox(width: 6),
                FloatingActionButton.small(heroTag: 'send', backgroundColor: green, onPressed: send,
                    child: const Icon(Icons.send, color: Colors.white)),
              ]),
            ),
            if (emoji)
              Wrap(children: [
                for (final e in ['😀', '😂', '😊', '😍', '😘', '😎', '😢', '😭', '😡', '👍', '🙏', '👏', '❤️', '🔥', '🎉', '😴'])
                  IconButton(onPressed: () => input.text += e, icon: Text(e, style: const TextStyle(fontSize: 26))),
              ]),
          ]),
        ),
      );
}
