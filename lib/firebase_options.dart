// Community build without a Firebase project. The app handles unavailable
// Firebase during startup and runs locally.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform =>
      throw UnsupportedError('Firebase is not configured for this build.');
}
