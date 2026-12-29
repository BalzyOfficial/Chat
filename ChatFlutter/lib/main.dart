import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'call.dart';
import 'chat.dart';
import 'email_login.dart';

const green = Color(0xFF0B7A4B);
final nav = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
      appId: String.fromEnvironment('FIREBASE_APP_ID'),
      messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
      projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
    ),
  );
  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );
  runApp(MaterialApp(
    title: 'Chat',
    navigatorKey: nav,
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: green,
      appBarTheme: const AppBarTheme(backgroundColor: green, foregroundColor: Colors.white),
    ),
    home: const Splash(),
  ));
}

class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(seconds: 2));

  @override
  void initState() {
    super.initState();
    a.forward().whenComplete(() {
      if (mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const Gate()));
      }
    });
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: green,
        body: Center(
          child: AnimatedBuilder(
            animation: a,
            builder: (_, __) => Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.002)
                ..rotateY((1 - a.value) * pi * 2),
              child: const Icon(Icons.chat, size: 130, color: Colors.white),
            ),
          ),
        ),
      );
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (_, s) => s.data == null ? const Login() : Home(key: ValueKey(s.data!.uid), user: s.data!),
      );
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final name = TextEditingController(), pass = TextEditingController();
  bool busy = false;

  Future<void> submit(bool register) async {
    final u = name.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(u) || pass.text.length < 6) {
      return toast('Username 3-20 huruf/angka/_, password minimal 6');
    }
    setState(() => busy = true);
    try {
      final auth = FirebaseAuth.instance;
      final email = '$u@chat.app';
      register
          ? await auth.createUserWithEmailAndPassword(email: email, password: pass.text)
          : await auth.signInWithEmailAndPassword(email: email, password: pass.text);
    } on FirebaseAuthException catch (e) {
      toast(e.code == 'email-already-in-use' ? 'Username sudah dipakai' : 'Gagal: ${e.code}');
    }
    if (mounted) setState(() => busy = false);
  }

  void toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Chat')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Username')),
          TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
          const SizedBox(height: 24),
          FilledButton(onPressed: busy ? null : () => submit(false), child: const Text('Masuk')),
          TextButton(onPressed: busy ? null : () => submit(true), child: const Text('Daftar akun baru')),
          OutlinedButton(
              onPressed: busy ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmailLogin())),
              child: const Text('Masuk dengan email')),
        ]),
      );
}

class Home extends StatefulWidget {
  final User user;
  const Home({super.key, required this.user});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late final me = widget.user.uid;
  late final myName = widget.user.email!.split('@').first;
  final users = FirebaseFirestore.instance.collection('users');
  final names = <String, Map<String, dynamic>>{};
  final last = <String, Map<String, dynamic>>{};
  final subs = <String, StreamSubscription>{};
  StreamSubscription? userSub;
  String? query;

  @override
  void initState() {
    super.initState();
    users.doc(me).set({'username': myName}, SetOptions(merge: true));
    Signal.listen(me);
    userSub = users.snapshots().listen((s) {
      for (final d in s.docs.where((d) => d.id != me)) {
        names[d.id] = d.data();
        subs[d.id] ??= chatRef(me, d.id).orderBy('at', descending: true).limit(1).snapshots().listen((m) {
          if (m.docs.isNotEmpty && mounted) setState(() => last[d.id] = m.docs.first.data());
        });
      }
      names[me] = s.docs.where((d) => d.id == me).firstOrNull?.data() ?? {};
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    userSub?.cancel();
    for (final s in subs.values) {
      s.cancel();
    }
    Signal.stop();
    super.dispose();
  }

  String name(String id) => '${names[id]?['username'] ?? '?'}';
  List<String> get contacts => names.keys.where((k) => k != me).toList()..sort((a, b) => name(a).compareTo(name(b)));

  void openChat(String id) => Navigator.push(context, MaterialPageRoute(
      builder: (_) => ChatPage(me: me, myName: myName, peer: id, peerName: name(id))));

  void call(String id, bool video) => Navigator.push(context, MaterialPageRoute(
      builder: (_) => CallPage(peer: id, peerName: name(id), myName: myName, video: video, me: me)));

  Widget chats() {
    final ids = last.keys.where((k) => name(k).contains(query ?? '')).toList()
      ..sort((a, b) => timeOf(last[b]!).compareTo(timeOf(last[a]!)));
    if (ids.isEmpty) return const Center(child: Text('Belum ada chat. Tekan tombol hijau.'));
    return ListView(children: [
      for (final id in ids)
        ListTile(
          leading: avatar(name(id)),
          title: Text(name(id), style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(preview(last[id]!), maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Text(clock(timeOf(last[id]!))),
          onTap: () => openChat(id),
        ),
    ]);
  }

  Widget statuses() {
    final since = DateTime.now().subtract(const Duration(hours: 24));
    return ListView(children: [
      ListTile(leading: avatar(myName), title: const Text('Status saya'),
          subtitle: const Text('Ketuk untuk memperbarui'), onTap: newStatus),
      const Padding(padding: EdgeInsets.all(16), child: Text('Pembaruan terkini')),
      for (final e in names.entries)
        if (e.value['status'] != null && (e.value['statusAt'] as Timestamp?)?.toDate().isAfter(since) == true)
          ListTile(
            leading: CircleAvatar(radius: 27, backgroundColor: green, child: avatar('${e.value['username']}')),
            title: Text('${e.value['username']}'),
            subtitle: Text('${e.value['status']}'),
          ),
    ]);
  }

  Widget calls() => ListView(children: [
        for (final id in contacts)
          ListTile(
            leading: avatar(name(id)),
            title: Text(name(id)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.call, color: green), onPressed: () => call(id, false)),
              IconButton(icon: const Icon(Icons.videocam, color: green), onPressed: () => call(id, true)),
            ]),
          ),
      ]);

  Future<void> newStatus() async {
    final c = TextEditingController();
    final t = await showDialog<String>(context: context, builder: (d) => AlertDialog(
          title: const Text('Status baru'),
          content: TextField(controller: c, autofocus: true, maxLength: 140),
          actions: [TextButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Kirim'))],
        ));
    if (t != null && t.isNotEmpty) {
      await users.doc(me).set({'status': t, 'statusAt': Timestamp.now()}, SetOptions(merge: true));
    }
  }

  void pickContact() => showModalBottomSheet(context: context, builder: (s) => ListView(children: [
        const ListTile(title: Text('Pilih kontak', style: TextStyle(fontWeight: FontWeight.bold))),
        for (final id in contacts)
          ListTile(leading: avatar(name(id)), title: Text(name(id)), onTap: () {
            Navigator.pop(s);
            openChat(id);
          }),
      ]));

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: query == null
                ? const Text('Chat')
                : TextField(autofocus: true, style: const TextStyle(color: Colors.white),
                    onChanged: (v) => setState(() => query = v.toLowerCase())),
            actions: [
              IconButton(icon: Icon(query == null ? Icons.search : Icons.close),
                  onPressed: () => setState(() => query = query == null ? '' : null)),
              PopupMenuButton(
                onSelected: (_) => FirebaseAuth.instance.signOut(),
                itemBuilder: (_) => [PopupMenuItem(value: 1, child: Text('Keluar ($myName)'))],
              ),
            ],
            bottom: const TabBar(
              labelColor: Colors.white, unselectedLabelColor: Colors.white70, indicatorColor: Colors.white,
              tabs: [Tab(text: 'Chat'), Tab(text: 'Status'), Tab(text: 'Panggilan')],
            ),
          ),
          body: TabBarView(children: [chats(), statuses(), calls()]),
          floatingActionButton: FloatingActionButton(
              backgroundColor: green, onPressed: pickContact,
              child: const Icon(Icons.chat, color: Colors.white)),
        ),
      );
}
