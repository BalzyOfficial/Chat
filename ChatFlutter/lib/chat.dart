import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'call.dart';

class ChatPage extends StatefulWidget {
  final String me, myName, peer, peerName;
  const ChatPage({super.key, required this.me, required this.myName, required this.peer, required this.peerName});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  late final messages = FirebaseFirestore.instance
      .collection('chats')
      .doc(([widget.me, widget.peer]..sort()).join('_'))
      .collection('messages');
  late final stream = messages.orderBy('at', descending: true).limit(200).snapshots();

  void send() {
    final t = input.text.trim();
    if (t.isEmpty) return;
    input.clear();
    messages.add({'from': widget.me, 'text': t, 'at': FieldValue.serverTimestamp()});
  }

  void call(bool video) => Navigator.push(context, MaterialPageRoute(
      builder: (_) => CallPage(peer: widget.peer, peerName: widget.peerName, myName: widget.myName, video: video)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.peerName), actions: [
          IconButton(icon: const Icon(Icons.call), onPressed: () => call(false)),
          IconButton(icon: const Icon(Icons.videocam), onPressed: () => call(true)),
        ]),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: StreamBuilder(
                stream: stream,
                builder: (_, s) {
                  if (s.hasError) return Center(child: Text('${s.error}'));
                  final docs = s.data?.docs ?? [];
                  return ListView.builder(
                    reverse: true,
                    itemCount: docs.length,
                    itemBuilder: (_, i) {
                      final mine = docs[i]['from'] == widget.me;
                      return Align(
                        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          padding: const EdgeInsets.all(10),
                          constraints: const BoxConstraints(maxWidth: 280),
                          decoration: BoxDecoration(
                            color: mine ? const Color(0xFFD5F7B8) : const Color(0xFFEDF3EF),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(docs[i]['text'], style: const TextStyle(color: Colors.black)),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Row(children: [
              const SizedBox(width: 12),
              Expanded(child: TextField(controller: input, onSubmitted: (_) => send(),
                  decoration: const InputDecoration(hintText: 'Ketik pesan'))),
              IconButton(icon: const Icon(Icons.send), onPressed: send),
            ]),
          ]),
        ),
      );
}
