import 'package:flutter_test/flutter_test.dart';
import 'package:transparencia_sjbv/features/empresas/empresas.dart';
import 'package:transparencia_sjbv/widgets/comuns.dart';

/// LGPD: CPF nunca aparece no app, nem quando a fonte (TCE-SP) o grava no
/// nome de empresas individuais (MEI). CNPJ continua visível.
void main() {
  test('remove CPF do nome e mantém CNPJ', () {
    expect(semCpf('FULANO DE TAL 12345678901'), 'FULANO DE TAL');
    expect(semCpf('FULANO 123.456.789-01 - ME'), 'FULANO - ME');
    expect(semCpf('EMPRESA 2000 LTDA'), 'EMPRESA 2000 LTDA');
    expect(semCpf('X 12.345.678/0001-90 LTDA'), 'X 12.345.678/0001-90 LTDA');
  });

  test('contratos e obras não mostram CPF', () {
    expect(cnpjOuProtegido('123.456.789-01'), contains('protegido'));
    expect(cnpjOuProtegido('02.351.006/0002-10'), '02.351.006/0002-10');
    expect(textoSemCpf('FULANO 12345678901'), 'FULANO');
  });
}
