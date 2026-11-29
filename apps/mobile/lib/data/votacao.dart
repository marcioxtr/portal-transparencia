import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../firebase_options.dart';

/// Cliente OAuth "web" do projeto (google-services.json, client_type 3).
/// O Android precisa dele para emitir o idToken aceito pelo Firebase Auth.
const _clienteWebGoogle = '875332040681-2lbrmcf330cegrsurnl8v0uu89j7209m.apps.googleusercontent.com';

/// Estado global: o Firebase subiu? (Falha = projeto ainda não configurado.)
bool firebaseAtivo = false;

/// Chamado no main(). Nunca derruba o app: se não houver configuração, a
/// votação fica desligada e o resto funciona.
Future<void> iniciarFirebase() async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode ? const AndroidDebugProvider() : const AndroidPlayIntegrityProvider(),
      providerApple: kDebugMode ? const AppleDebugProvider() : const AppleAppAttestWithDeviceCheckFallbackProvider(),
    );
    await GoogleSignIn.instance.initialize(serverClientId: _clienteWebGoogle);
    firebaseAtivo = true;
  } on Object catch (e) {
    debugPrint('Votação desligada: $e');
    firebaseAtivo = false;
  }
}

/// Usuário logado (ou null).
final usuarioProvider = StreamProvider<User?>((ref) {
  if (!firebaseAtivo) return Stream.value(null);
  return FirebaseAuth.instance.authStateChanges();
});

Future<void> entrarComGoogle() async {
  final conta = await GoogleSignIn.instance.authenticate();
  final cred = GoogleAuthProvider.credential(idToken: conta.authentication.idToken);
  await FirebaseAuth.instance.signInWithCredential(cred);
}

Future<void> sair() async {
  await GoogleSignIn.instance.signOut();
  await FirebaseAuth.instance.signOut();
}

/// Período eleitoral (mesma regra das regras do Firestore): 16/08 a 31/10 de
/// anos pares. Nele, a contagem dos votos fica oculta (Lei 9.504/97, art. 33, §5º).
bool emPeriodoEleitoral([DateTime? agora]) {
  final t = (agora ?? DateTime.now()).toUtc();
  return t.year.isEven && ((t.month == 8 && t.day >= 16) || t.month == 9 || t.month == 10);
}

/// Grava o voto. As regras do Firestore conferem login, 1 voto por conta,
/// formato do eleito e o freio de 5 s entre votos.
Future<void> votar(String politicoId, {required bool aprova}) async {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  await FirebaseFirestore.instance.doc('votos/${uid}_$politicoId').set({
    'uid': uid,
    'politicoId': politicoId,
    'voto': aprova ? 'aprova' : 'desaprova',
    'em': FieldValue.serverTimestamp(),
  });
}

/// Placar público de um político: (aprova, desaprova), contado pelo próprio
/// Firestore (consulta de contagem, gratuita no plano Spark). Null se oculto.
final placarProvider = FutureProvider.autoDispose.family<(int, int)?, String>((ref, id) async {
  if (!firebaseAtivo || emPeriodoEleitoral()) return null;
  final base = FirebaseFirestore.instance.collection('votos').where('politicoId', isEqualTo: id);
  final r = await Future.wait([
    base.where('voto', isEqualTo: 'aprova').count().get(),
    base.where('voto', isEqualTo: 'desaprova').count().get(),
  ]);
  return (r[0].count ?? 0, r[1].count ?? 0);
});

/// Configuração pública derivada localmente (não depende de servidor).
final configVotacaoProvider = Provider<Map<String, dynamic>>((ref) => {
      'ocultarResultados': emPeriodoEleitoral(),
      'motivo': 'Período eleitoral: a lei proíbe divulgar enquetes sobre candidatos (Lei 9.504/97, art. 33, §5º). Você ainda pode votar.',
    });

/// Votos que o usuário logado já deu: politicoId → 'aprova' | 'desaprova'.
final meusVotosProvider = StreamProvider<Map<String, String>>((ref) {
  final u = ref.watch(usuarioProvider).value;
  if (!firebaseAtivo || u == null) return Stream.value(const {});
  return FirebaseFirestore.instance
      .collection('votos')
      .where('uid', isEqualTo: u.uid)
      .snapshots()
      .map((q) => {for (final d in q.docs) d['politicoId'] as String: d['voto'] as String});
});

/// Mensagem amigável para erros da função.
String mensagemErroVoto(Object e) {
  if (e is FirebaseException && e.code == 'permission-denied') {
    return 'Você já votou neste eleito. O voto é definitivo.';
  }
  return 'Não foi possível registrar o voto. Verifique sua conexão.';
}
