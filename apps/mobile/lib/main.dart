import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app/app.dart';
import 'data/votacao.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  await iniciarFirebase();
  runApp(
    ProviderScope(
      // O ClienteHttp já faz retry (só em 5xx/rede). O retry do Riverpod
      // deixaria a tela em "carregando" por minutos quando a fonte está fora.
      retry: (_, __) => null,
      child: const TransparenciaApp(),
    ),
  );
}
