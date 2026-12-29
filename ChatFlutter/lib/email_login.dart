import 'dart:convert';
import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

/// Email diverifikasi dengan kode dari Supabase, lalu masuk ke Firebase
/// memakai password acak yang disimpan di metadata akun Supabase tersebut.
class EmailLogin extends StatefulWidget {
  const EmailLogin({super.key});
  @override
  State<EmailLogin> createState() => _EmailLoginState();
}

class _EmailLoginState extends State<EmailLogin> {
  final email = TextEditingController(), code = TextEditingController();
  final sb = Supabase.instance.client;
  String? sentTo;
  bool busy = false;

  Future<void> run(Future<void> Function() job) async {
    setState(() => busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e')));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> sendCode() => run(() async {
        final e = email.text.trim().toLowerCase();
        if (!e.contains('@') || e.endsWith('@chat.app')) throw 'Email tidak valid';
        await sb.auth.signInWithOtp(email: e);
        if (mounted) setState(() => sentTo = e);
      });

  Future<void> verify() => run(() async {
        final res = await sb.auth.verifyOTP(type: OtpType.email, email: sentTo!, token: code.text.trim());
        var pass = res.user?.userMetadata?['fp'] as String?;
        if (pass == null) {
          final r = Random.secure();
          pass = base64UrlEncode(List.generate(32, (_) => r.nextInt(256)));
          await sb.auth.updateUser(UserAttributes(data: {'fp': pass}));
        }
        await sb.auth.signOut(scope: SignOutScope.local);
        final fb = FirebaseAuth.instance;
        try {
          await fb.signInWithEmailAndPassword(email: sentTo!, password: pass);
        } on FirebaseAuthException {
          await fb.createUserWithEmailAndPassword(email: sentTo!, password: pass);
        }
        if (mounted) Navigator.pop(context);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Masuk dengan email')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          TextField(controller: email, enabled: sentTo == null, keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email')),
          if (sentTo != null)
            TextField(controller: code, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Kode verifikasi dari email')),
          const SizedBox(height: 24),
          FilledButton(onPressed: busy ? null : (sentTo == null ? sendCode : verify),
              child: Text(sentTo == null ? 'Kirim kode' : 'Verifikasi')),
          if (sentTo != null)
            TextButton(onPressed: busy ? null : () => setState(() => sentTo = null),
                child: const Text('Ganti email / kirim ulang')),
        ]),
      );
}
