// ARQUIVO PROVISÓRIO — será substituído por `flutterfire configure` quando o
// projeto Firebase "to-de-olho-sjbv" estiver criado. Enquanto isso, a votação
// aparece como "em breve" e o resto do app funciona normalmente.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform =>
      throw UnsupportedError('Firebase ainda não configurado (rode flutterfire configure).');
}
