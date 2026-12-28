import 'dart:async';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'call.dart';
import 'chat.dart';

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
  late final users = FirebaseFirestore.instance.collection('users');
  String q = '';

  @override
  void initState() {
    super.initState();
    users.doc(me).set({'username': myName});
    Signal.listen(me);
  }

  @override
  void dispose() {
    Signal.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Chat ($myName)'), actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: FirebaseAuth.instance.signOut),
        ]),
        body: Column(children: [
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari username'),
            onChanged: (v) => setState(() => q = v.toLowerCase()),
          ),
          Expanded(
            child: StreamBuilder(
              stream: users.snapshots(),
              builder: (_, s) {
                if (s.hasError) return Center(child: Text('${s.error}'));
                final docs = (s.data?.docs ?? [])
                    .where((d) => d.id != me && '${d['username']}'.contains(q))
                    .toList();
                return ListView(children: [
                  for (final d in docs)
                    ListTile(
                      leading: CircleAvatar(child: Text('${d['username']}'[0].toUpperCase())),
                      title: Text('${d['username']}'),
                      onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => ChatPage(me: me, myName: myName, peer: d.id, peerName: d['username']))),
                    ),
                ]);
              },
            ),
          ),
        ]),
      );
}
