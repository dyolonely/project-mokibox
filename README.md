# mokibox

A new Flutter project.

## Menjalankan dengan backend

Build debug Android mengizinkan HTTP untuk backend lokal. Jalankan dengan
endpoint yang sama seperti stack lokal:

```bash
flutter run \
	--dart-define=API_BASE_URL=https://api.mokibox.my.id \
	--dart-define=OIDC_ISSUER_URL=https://auth.mokibox.my.id
```

Untuk release atau server publik, gunakan HTTPS:

```bash
flutter build apk --release \
	--dart-define=API_BASE_URL=https://api.mokibox.my.id \
	--dart-define=OIDC_ISSUER_URL=https://auth.mokibox.my.id \
	--dart-define=OIDC_CLIENT_ID=392157075377090563 \
	--dart-define=OIDC_APPLICATION_ID=392157075377025027 \
	--dart-define=OIDC_API_CLIENT_ID=392147271896133635 \
	--dart-define=OIDC_API_PROJECT_ID=392147270604222467
```

Perangkat yang menjalankan app harus dapat me-resolve dan mengakses kedua
domain tersebut. Backend lokal juga harus sudah berjalan sebelum login.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
