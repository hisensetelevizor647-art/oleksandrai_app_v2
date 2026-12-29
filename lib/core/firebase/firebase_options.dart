import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  static FirebaseOptions get currentPlatform => oleksandrAi;

  static const FirebaseOptions oleksandrAi = FirebaseOptions(
    apiKey: 'AIzaSyC9LEhBI--8tzwRy61XZbafupcP0NcnIi4',
    appId: '1:1034187669203:web:dfff76fe755ccf9cb15e26',
    messagingSenderId: '1034187669203',
    projectId: 'oleksandrai-f5565',
    authDomain: 'oleksandrai-f5565.firebaseapp.com',
    storageBucket: 'oleksandrai-f5565.firebasestorage.app',
  );
}
