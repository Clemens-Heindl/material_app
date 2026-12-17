# 81er Material App – development

The user guide is the [README](../README.md) in the repository root. Run all commands below in this `code` folder.

## Setup

1. Install [Flutter](https://docs.flutter.dev/get-started/install) and run `flutter pub get`.
2. In the Firebase Console of the project `er-material-app`, enable **Email/Password** under *Authentication → Sign-in method*.
3. Deploy the security rules from `firestore.rules` with `firebase deploy --only firestore:rules`.
4. Set the first admin by hand: after registering, set the field `permission` of the document `users/<uid>` in Firestore to `Admin`. From then on, admins can change roles in the app.

## Releasing a new version

1. Raise `version` in `pubspec.yaml` and add the changes to the changelog in the root README.
2. Build with `flutter build apk --release` and rename `build/app/outputs/flutter-apk/app-release.apk` to `81er-material-app.apk`.
3. Push the code, then publish it as a GitHub release, e.g. `gh release create v<version>-beta 81er-material-app.apk --title "Version <version> Beta" --notes "…"`.

The APK must always be named `81er-material-app.apk` and the release must not be marked as a pre-release, so the README's download link (`releases/latest`) gets the newest version.
