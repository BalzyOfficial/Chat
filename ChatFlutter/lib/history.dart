import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'chat.dart';

CollectionReference<Map<String, dynamic>> callRef(String uid) =>
    FirebaseFirestore.instance.collection('users').doc(uid).collection('calls');

class CallsTab extends StatelessWidget {
  final String me;
  final String? peer;
  final void Function(String id, bool video) call;
  const CallsTab({super.key, required this.me, required this.call, this.peer});

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: callRef(me).orderBy('at', descending: true).limit(200).snapshots(),
        builder: (_, s) {
          var list = (s.data?.docs ?? []).map((d) => d.data()).toList();
          final seen = <String>{};
          list = list.where((c) => peer == null ? seen.add(c['peer']) : c['peer'] == peer).toList();
          if (list.isEmpty) return const Center(child: Text('Belum ada riwayat panggilan'));
          return ListView(children: [
            for (final c in list)
              ListTile(
                leading: avatar('${c['name']}'),
                title: Text('${c['name']}'),
                subtitle: Text('${c['out'] ? '↗ Keluar' : c['sec'] > 0 ? '↙ Masuk' : '↙ Tak terjawab'}  '
                    '${timeOf(c).day}/${timeOf(c).month} ${clock(timeOf(c))}  ${c['sec']} dtk'),
                trailing: IconButton(icon: Icon(c['video'] ? Icons.videocam : Icons.call),
                    onPressed: () => call(c['peer'], c['video'])),
                onTap: peer != null ? null : () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => Scaffold(appBar: AppBar(title: Text('${c['name']}')),
                        body: CallsTab(me: me, call: call, peer: c['peer'])))),
              ),
          ]);
        },
      );
}
