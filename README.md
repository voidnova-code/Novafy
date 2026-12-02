# Novafy

Novafy is a community music player with a shared Supabase-backed song catalog.
Approved users can upload songs and create discoverable playlists. Audio is
uploaded directly from the file picker to private Supabase Storage and streamed
using short-lived signed URLs.

## Supabase setup

1. Create a Supabase project and enable email/password authentication.
2. In the Supabase SQL Editor, run [`supabase/schema.sql`](supabase/schema.sql).
   It creates the private music bucket and policies, shared playlist catalog,
   profile approval tables, app-usage reporting, and server-side access checks.
   It also exposes `user_access_cache` as a compatibility view for older app
   builds. If you previously set up Novafy, run this updated schema again to
   enable the shared catalog, admin-only song deletion, and that compatibility
   view.
3. In Supabase **Authentication → URL Configuration → Redirect URLs**, add
   both `com.example.novafy://auth-callback` and
   `com.example.novafy://reset-password` to **Additional Redirect URLs**.
   The first returns signup confirmation links to the Android app; the second
   returns password recovery links. Signup requests the callback explicitly,
   so confirmation emails should no longer redirect to a localhost Site URL.
4. The app includes this project's public Supabase URL and publishable key as
   client-side defaults, so plain `flutter run` connects automatically. These
   are public client credentials, not a `service_role` secret. To override
   them for another environment, pass the URL and **anon/publishable key**:

   ```powershell
   flutter run `
     --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co `
     --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
   ```

### Android release signing

The Android release build reads upload-keystore settings from environment
variables and never stores passwords in the repository. Create and securely
back up an upload keystore before publishing; losing it can prevent future
updates to the same Play Store app. For example, on Windows:

```powershell
keytool -genkey -v `
  -keystore "$env:USERPROFILE\novafy-upload.jks" `
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Set these variables in the build environment or CI secret store:
`NOVAFY_UPLOAD_STORE_FILE`, `NOVAFY_UPLOAD_STORE_PASSWORD`,
`NOVAFY_UPLOAD_KEY_ALIAS`, and `NOVAFY_UPLOAD_KEY_PASSWORD`. Then build:

```powershell
flutter build appbundle --release `
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Use `flutter build apk --release` instead when an APK is specifically needed.
If no signing variables are set, Gradle signs with the debug key for local
testing only; that APK must not be uploaded to Google Play. A partial set of
signing variables causes the build to fail.

Before creating the Play Store listing, replace the placeholder application ID
`com.example.novafy` with a unique, permanent ID that you control. Keep the ID
consistent with the Android package, recovery deep link and Supabase redirect
allowlist; changing it after publishing creates a different app.

### Admin access and profile approvals

The email `sayankumarr02@gmail.com` is granted admin status by the SQL setup.
If that account is created after you run the schema, run this once in the
Supabase SQL Editor after creating the account:

```sql
insert into public.app_admins (user_id)
select id
from auth.users
where lower(email) = lower('sayankumarr02@gmail.com')
on conflict (user_id) do nothing;

update public.user_access as access
set status = 'approved'
from auth.users as users
where access.user_id = users.id
  and lower(users.email) = lower('sayankumarr02@gmail.com');
```

New profiles start as pending. Existing Supabase accounts are imported as
pending when the schema is first run, so review those accounts too. The admin
dashboard appears on the home screen only for the seeded admin account; it
lists pending profiles to approve or decline and charts daily active users plus
app sessions for the last 14 days.
App sessions are recorded when an approved user opens the app; playback
behavior and song choices are not tracked. Pending and declined accounts are
blocked from the app and music catalog by both the app and Supabase
row/storage policies. Approved users can browse and play all catalog songs,
upload songs, and create playlists visible to other approved users. Likes and
saved playlists belong to each user's own library. Only an admin can delete a
song or its cloud audio/artwork; users can remove songs from their own likes
and playlists without deleting the shared song.

The app intentionally does not contain project credentials. A legacy anon key
can also be passed as `SUPABASE_ANON_KEY`. Never use a Supabase `service_role`
key in a client app. Users must create a profile with a name, email, nickname,
and password, then log in with their email and password. Supabase Auth
stores the email/password and the name/nickname account metadata. The app keeps
a local copy of the name, email, and nickname, but never stores the password.
If the email is already registered but the password is unknown, choose **Log
in → Forgot password?** and follow the email link to set a new password.
Supabase's persisted session keeps a user signed in on the same installation;
uninstalling removes that local session and profile copy without deleting the
cloud account. When users choose an audio file, Novafy uploads it directly to
the shared catalog without making an app-private audio copy. Song names, artist
names, cover art, playlists, and play history are fetched from or synced to Supabase;
the app clears legacy song-related preferences and its old app-owned music and
cover folders when loading the cloud library. Custom cover art is uploaded to
the private bucket and rendered from a signed URL. Your Library shows your
Liked playlist, playlists you created or saved from friends, and only songs
you uploaded. Use **Find playlists** to browse and add friends' playlists.

## Development

```powershell
flutter pub get
flutter analyze
flutter test
```
