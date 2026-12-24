# prawah_sarthi

Genralized app

## Getting Started

This project is a starting point for a Flutter application.

## Supabase setup

The app has the Supabase project URL and publishable key configured as defaults
in `lib/supabase_config.dart`. To override them locally, copy
`supabase_config.example.json` to `supabase_config.json`, fill in the values,
and run the app with:

```sh
flutter run --dart-define-from-file=supabase_config.json
```

The local override file is ignored by Git. The publishable key is intended for
client apps; never put a `service_role` or secret key in Flutter.

Email/password sign-in uses Supabase Auth. Work ID sign-in uses the
`login-with-municipal-id` Edge Function, which maps `profiles.municipal_id` to
`profiles.id` and verifies the password through Supabase Auth. The `id` column
must contain the corresponding `auth.users.id`. Deploy it from the project root
after linking the project:

```sh
supabase login
supabase link --project-ref tszmhltyqfuzolortvgi
supabase functions deploy login-with-municipal-id
```

The function reads `SUPABASE_SERVICE_ROLE_KEY` only from the Supabase Edge
Function environment; that key must never be added to Flutter or committed.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
