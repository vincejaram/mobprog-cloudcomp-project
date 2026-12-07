import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => web;

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: "AIzaSyDmNF46caT60_o9rRhWEAGl_xPyYyJMmSc",
    authDomain: "buddy-system-b9b19.firebaseapp.com",
    projectId: "buddy-system-b9b19",
    storageBucket: "buddy-system-b9b19.firebasestorage.app",
    messagingSenderId: "938650343940",
    appId: "1:938650343940:web:4d679431a7c379e8e53351",
  );
}
