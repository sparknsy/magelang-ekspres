import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class FirebaseConfig {
  static const String apiKey = 'AIzaSyBWE_auug5WUJV5dNdV4FJH3Yvh3FmeUBo';
  static const String authDomain = 'magelang-ekspres.firebaseapp.com';
  static const String projectId = 'magelang-ekspres';
  static const String storageBucket = 'magelang-ekspres.firebasestorage.app';
  static const String messagingSenderId = '727257352191';
  static const String appId = '1:727257352191:web:57ff7cecacfb40493b09CA';
  static const String measurementId = 'G-DW1DEN6BC7';

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return const FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: messagingSenderId,
        projectId: projectId,
        authDomain: authDomain,
        storageBucket: storageBucket,
        measurementId: measurementId,
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return const FirebaseOptions(
          apiKey: apiKey,
          appId: appId,
          messagingSenderId: messagingSenderId,
          projectId: projectId,
          storageBucket: storageBucket,
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return const FirebaseOptions(
          apiKey: apiKey,
          appId: appId,
          messagingSenderId: messagingSenderId,
          projectId: projectId,
          storageBucket: storageBucket,
          iosBundleId: 'com.magelangekspres.digital',
        );
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      default:
        return const FirebaseOptions(
          apiKey: apiKey,
          appId: appId,
          messagingSenderId: messagingSenderId,
          projectId: projectId,
          storageBucket: storageBucket,
        );
    }
  }

  static Future<FirebaseApp?> initialize() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        return Firebase.app();
      }
      return await Firebase.initializeApp(
        options: currentPlatform,
      );
    } catch (e) {
      debugPrint('[FirebaseConfig] Warning during Firebase initialization: $e');
      return null;
    }
  }
}
