import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return ios;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        return windows;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyC9LEhBI--8tzwRy61XZbafupcP0NcnIi4',
    appId: '1:1034187669203:web:dfff76fe755ccf9cb15e26',
    messagingSenderId: '1034187669203',
    projectId: 'oleksandrai-f5565',
    authDomain: 'oleksandrai-f5565.firebaseapp.com',
    storageBucket: 'oleksandrai-f5565.firebasestorage.app',
    measurementId: 'G-1F5YQDYNK5',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyC9LEhBI--8tzwRy61XZbafupcP0NcnIi4',
    appId: '1:1034187669203:android:oleksandraiappnative',
    messagingSenderId: '1034187669203',
    projectId: 'oleksandrai-f5565',
    storageBucket: 'oleksandrai-f5565.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyC9LEhBI--8tzwRy61XZbafupcP0NcnIi4',
    appId: '1:1034187669203:ios:oleksandraiappnative',
    messagingSenderId: '1034187669203',
    projectId: 'oleksandrai-f5565',
    storageBucket: 'oleksandrai-f5565.firebasestorage.app',
    iosBundleId: 'ai.oleksandrai.app',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyC9LEhBI--8tzwRy61XZbafupcP0NcnIi4',
    appId: '1:1034187669203:web:dfff76fe755ccf9cb15e26',
    messagingSenderId: '1034187669203',
    projectId: 'oleksandrai-f5565',
    authDomain: 'oleksandrai-f5565.firebaseapp.com',
    storageBucket: 'oleksandrai-f5565.firebasestorage.app',
  );
}
