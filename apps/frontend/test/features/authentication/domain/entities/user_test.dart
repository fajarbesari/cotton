import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/pin.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('User entity', () {
    User sample({Pin? pin}) {
      return User(
        id: 1,
        login: const Login(id: 10, username: 'alice', password: 'hashed'),
        firstname: 'Alice',
        lastname: 'Doe',
        pin: pin,
      );
    }

    test('happy path: toDbMap/fromDbMap roundtrip with pin', () {
      final user = sample(pin: const Pin(id: 5, pin: 'token-123'));
      final restored = UserDbX.fromDbMap(user.toDbMap());

      expect(restored.id, user.id);
      expect(restored.login.username, 'alice');
      expect(restored.firstname, 'Alice');
      expect(restored.lastname, 'Doe');
      expect(restored.pin?.pin, 'token-123');
    });

    test('edge case: roundtrip with null optional fields', () {
      const user = User(login: Login(username: 'bob', password: 'pw'));
      final restored = UserDbX.fromDbMap(user.toDbMap());

      expect(restored.id, isNull);
      expect(restored.firstname, isNull);
      expect(restored.lastname, isNull);
      expect(restored.pin, isNull);
    });

    test('happy path: fullname concatenates firstname and lastname', () {
      final user = sample();
      expect(user.fullname, 'AliceDoe');
    });

    test('edge case: fullname handles null names', () {
      const user = User(login: Login(username: 'x', password: 'y'));
      expect(user.fullname, '');
    });

    test('the username is separate from the email', () {
      const user = User(
        login: Login(username: 'zoe.l@example.com', password: 'y'),
      );
      expect(user.email, 'zoe.l@example.com');
      expect(user.displayName, 'zoe.l');
      expect(sample().email, isNull);
      expect(sample().displayName, 'alice');
    });

    test('negative: malformed login json throws', () {
      final map = sample().toDbMap();
      map['login'] = '{bad json';
      expect(() => UserDbX.fromDbMap(map), throwsA(isA<FormatException>()));
    });
  });

  group('Login entity', () {
    test('happy path: db roundtrip', () {
      const login = Login(id: 1, username: 'u', password: 'p');
      final restored = LoginDbX.fromDbMap(login.toDbMap());
      expect(restored, login);
    });
  });

  group('Pin entity', () {
    test('happy path: db/json roundtrip', () {
      const pin = Pin(id: 2, pin: 'secret');
      expect(PinDbX.fromDbMap(pin.toDbMap()), pin);
      expect(Pin.fromJson(pin.toJson()), pin);
    });
  });
}
