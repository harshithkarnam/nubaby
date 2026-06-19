import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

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
        return macos;
      case TargetPlatform.windows:
        return windows;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBcqIhqwyUPKZ5VvTBvBBeSUIJ_TWDsELI',
    appId: '1:68729835831:web:0d8f005a9bd97ed9ce0ab2',
    messagingSenderId: '68729835831',
    projectId: 'ai-powered-baby-meal-tracker',
    authDomain: 'ai-powered-baby-meal-tracker.firebaseapp.com',
    storageBucket: 'ai-powered-baby-meal-tracker.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBcqIhqwyUPKZ5VvTBvBBeSUIJ_TWDsELI',
    appId: '1:68729835831:android:3cedc038ac4298adce0ab2',
    messagingSenderId: '68729835831',
    projectId: 'ai-powered-baby-meal-tracker',
    storageBucket: 'ai-powered-baby-meal-tracker.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDciwcCD_C1edsIIRl-sDaVmuKoYwKGPoQ',
    appId: '1:68729835831:ios:3d643a151814d6ebce0ab2',
    messagingSenderId: '68729835831',
    projectId: 'ai-powered-baby-meal-tracker',
    storageBucket: 'ai-powered-baby-meal-tracker.firebasestorage.app',
    iosBundleId: 'com.antigravity.babyMealTracker',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyDciwcCD_C1edsIIRl-sDaVmuKoYwKGPoQ',
    appId: '1:68729835831:ios:3d643a151814d6ebce0ab2',
    messagingSenderId: '68729835831',
    projectId: 'ai-powered-baby-meal-tracker',
    storageBucket: 'ai-powered-baby-meal-tracker.firebasestorage.app',
    iosBundleId: 'com.antigravity.babyMealTracker',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyBcqIhqwyUPKZ5VvTBvBBeSUIJ_TWDsELI',
    appId: '1:68729835831:web:5f6d753766548345ce0ab2',
    messagingSenderId: '68729835831',
    projectId: 'ai-powered-baby-meal-tracker',
    authDomain: 'ai-powered-baby-meal-tracker.firebaseapp.com',
    storageBucket: 'ai-powered-baby-meal-tracker.firebasestorage.app',
  );
}
