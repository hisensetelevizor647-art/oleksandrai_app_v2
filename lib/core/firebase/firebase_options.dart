import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  static FirebaseOptions get currentPlatform {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return android;
    }
    return oleksandrAi;
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD19v2wYw2OXq-mdVFslFKkAk1bS_pb_rE',
    appId: '1:1034187669203:android:989d56f16d3a6dd2b15e26',
    messagingSenderId: '1034187669203',
    projectId: 'oleksandrai-f5565',
    storageBucket: 'oleksandrai-f5565.firebasestorage.app',
  );

  static const FirebaseOptions oleksandrAi = FirebaseOptions(
    apiKey: 'AIzaSyC9LEhBI--8tzwRy61XZbafupcP0NcnIi4',
    appId: '1:1034187669203:web:dfff76fe755ccf9cb15e26',
    messagingSenderId: '1034187669203',
    projectId: 'oleksandrai-f5565',
    authDomain: 'oleksandrai-f5565.firebaseapp.com',
    storageBucket: 'oleksandrai-f5565.firebasestorage.app',
  );
}
