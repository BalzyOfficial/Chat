# Chat (app.chat.com) - Flutter

## 1. Firebase
1. Buat project, tambah app Android dengan package `app.chat.com`.
2. Authentication > aktifkan Email/Password.
3. Buat Firestore Database, tempel isi `firestore.rules` di tab Rules, Publish.

## 2. Supabase
Buat project saja (tidak perlu tabel). Salin Project URL dan anon key.
Pastikan Realtime mengizinkan public channel.

## 3. GitHub
Upload semua isi folder (termasuk `.github`).
Settings > Secrets and variables > Actions > New secret, nama `APP_CONFIG`:

    {
      "FIREBASE_API_KEY": "dari google-services.json: current_key",
      "FIREBASE_APP_ID": "mobilesdk_app_id",
      "FIREBASE_SENDER_ID": "project_number",
      "FIREBASE_PROJECT_ID": "project_id",
      "SUPABASE_URL": "https://xxxx.supabase.co",
      "SUPABASE_ANON_KEY": "anon key"
    }

Opsional (panggilan beda jaringan): tambah TURN_URL, TURN_USER, TURN_PASS.

Tab Actions > Build APK > Run workflow, lalu unduh `Chat-apk`.

## Batasan
- Panggilan masuk hanya muncul saat aplikasi penerima sedang terbuka.
- Channel sinyal Supabase bersifat publik; amankan sebelum dipakai umum.
