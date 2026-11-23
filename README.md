# Count My Hours

Count My Hours helps you record shifts and check your pay.

## Build it

Clone the app repository and install its packages. The clone includes the kit code.

```sh
git clone https://github.com/Midknight56/count-my-hours.git
cd count-my-hours
npm ci
npm --prefix web ci
```

Copy `.env.example` to `.env.local` in the app root. Fill it in with your Firebase project and App Check settings. Then build the web app.

```sh
npm --prefix web run build
```

For Android, install JDK 17 and the Android SDK for API 37. Set `ANDROID_HOME` to the SDK folder or set `sdk.dir` in `android/local.properties`.

Download `google-services.json` from Firebase for `com.midknightltd.countmyhours`. Put it in `configs/count-my-hours/`. The example file shows what goes there. Keep both local settings files out of Git.

```sh
cd android
./gradlew :app:assembleRelease
```

On Windows, use `.\gradlew.bat :app:assembleRelease` from the `android` folder.

Run `npm run test:shared`, `npm run typecheck`, and `npm run test:rules` from the app root to check the shared code and access rules.
The access tests use the Firestore emulator and need Java 21 or newer.

## An app's own shared files

Put app text in `shared/tables/strings.domain.en.json`, app events in
`shared/tables/events.domain.json`, and app workspace fields in
`shared/schemas/workspace_fields.schema.json`.
The shell reads these files along with its own. A text key, event name, or
workspace field name can appear only once across the shell and app files.
