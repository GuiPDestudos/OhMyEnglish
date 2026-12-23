import 'package:flutter_test/flutter_test.dart';
import 'package:ohmyenglish/features/auth/domain/validators.dart';

void main() {
  group('validateEmail', () {
    test('rejeita vazio e formato inválido', () {
      expect(validateEmail(''), isNotNull);
      expect(validateEmail(null), isNotNull);
      expect(validateEmail('a@b'), isNotNull);
      expect(validateEmail('a b@c.com'), isNotNull);
      expect(validateEmail('@c.com'), isNotNull);
    });
    test('aceita válido, com espaços ao redor', () {
      expect(validateEmail('a@b.co'), isNull);
      expect(validateEmail('  ana.s+x@mail.com.br '), isNull);
    });
  });

  group('validatePassword', () {
    test('7 caracteres → mensagem em pt-BR', () {
      expect(validatePassword('1234567'), contains('8 caracteres'));
    });
    test('8 ok, 129 não', () {
      expect(validatePassword('12345678'), isNull);
      expect(validatePassword('a' * 129), isNotNull);
      expect(validatePassword(''), isNotNull);
    });
  });

  group('validateName', () {
    test('vazio/espaços inválidos; 1..60 ok', () {
      expect(validateName('   '), isNotNull);
      expect(validateName('A'), isNull);
      expect(validateName('a' * 60), isNull);
      expect(validateName('a' * 61), isNotNull);
    });
  });
}
