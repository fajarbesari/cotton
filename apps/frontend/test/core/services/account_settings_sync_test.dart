import 'dart:convert';

import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:cotton/core/services/account_settings_sync.dart';
import 'package:cotton/core/services/key_envelope_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/fakes.dart';

/// Does what the real backend does with settings.
class _Backend {
  final items = <String, Map<String, dynamic>>{};
  final requests = <http.Request>[];
  var revision = 0;

  /// Answers every PUT with this instead.
  int? refuse;
  bool old = false;

  /// Runs before a PUT is stored.
  Future<void> Function()? beforePut;

  int get puts => requests.where((r) => r.method == 'PUT').length;

  late final client = MockClient((request) async {
    requests.add(request);
    http.Response json(Object body, [int status = 200]) =>
        http.Response(jsonEncode(body), status);
    if (old) return json({'error': 'Route not found'}, 404);
    if (request.method == 'GET') {
      final after = int.parse(request.url.queryParameters['after']!);
      return json({
        'items': [
          for (final item in items.values)
            if (item['revision'] as int > after) item,
        ],
        'revision': revision,
      });
    }
    if (refuse != null) return json({'error': 'no'}, refuse!);
    await beforePut?.call();
    final name = request.url.pathSegments.last;
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    final now = DateTime.now().toUtc();
    var at = DateTime.parse(body['updatedAt'] as String);
    if (at.isAfter(now.add(const Duration(minutes: 5)))) at = now;
    final existing = items[name];
    if (existing != null &&
        !at.isAfter(DateTime.parse(existing['updatedAt'] as String))) {
      return json(existing, 409);
    }
    return json(
      items[name] = {
        ...body,
        'name': name,
        'updatedAt': at.toIso8601String(),
        'revision': ++revision,
      },
    );
  });
}

class _Setting extends SyncedSetting {
  _Setting(this.name);
  @override
  final String name;
  String? value;
  bool initial = false;
  bool broken = false;

  @override
  Future<List<int>?> read(int userId) async =>
      value == null ? null : utf8.encode(value!);
  @override
  Future<void> write(int userId, List<int> bytes) async {
    if (broken) throw StateError('disk full');
    final text = utf8.decode(bytes);
    if (text == 'nonsense') throw const FormatException('nonsense');
    value = text;
  }

  @override
  Future<bool> isInitial(int userId) async => initial;
}

class _Device {
  _Device(_Backend backend) {
    _sync = AccountSettingsSync(
      CottonApiClient(client: backend.client, baseUrl: 'http://localhost')
        ..setToken('token'),
      storage,
      KeyEnvelopeService(),
      [pin, avatar],
    );
  }

  final storage = FakeSecureStorage();
  final pin = _Setting('pin');
  final avatar = _Setting('avatar');
  late final AccountSettingsSync _sync;

  Future<bool> sync({int key = 7}) => _sync.sync(
    userId: 1,
    amk: List.filled(32, key),
    scoped: (name) => '$name.account',
  );

  Future<void> setPin(String value) async {
    pin.value = value;
    await _sync.markChanged(1, 'pin');
    // Distinct times make "last" unambiguous.
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

void main() {
  late _Backend backend;
  late _Device web;
  late _Device phone;

  setUp(() {
    backend = _Backend();
    web = _Device(backend);
    phone = _Device(backend);
  });

  test('a PIN made on one device works on the next, and nothing is sent twice',
      () async {
    await web.setPin('1234567');
    expect(await web.sync(), isFalse);
    expect(await phone.sync(), isTrue);
    expect(phone.pin.value, '1234567');

    for (final device in [web, phone, web, phone]) {
      expect(await device.sync(), isFalse);
    }
    expect(backend.puts, 1);
  });

  test('the backend gets nothing it can read', () async {
    await web.setPin('1234567');
    await web.sync();
    final put = backend.requests.firstWhere((r) => r.method == 'PUT');
    final sent = jsonDecode(put.body) as Map<String, dynamic>;
    expect(sent.keys, {'nonce', 'cipherText', 'mac', 'updatedAt'});
    for (final hidden in ['1234567', base64Encode(utf8.encode('1234567'))]) {
      expect(put.body, isNot(contains(hidden)));
    }
  });

  test('a value cannot be passed off as another setting', () async {
    await web.setPin('1234567');
    await web.sync();
    backend.items['avatar'] = {...backend.items.remove('pin')!, 'name': 'avatar'};
    expect(await phone.sync(), isFalse);
    expect(phone.avatar.value, isNull);
  });

  test('the last change wins, in both directions', () async {
    await web.setPin('1111111');
    await web.sync();
    await phone.sync();
    await phone.setPin('2222222'); // offline
    await web.setPin('3333333');
    await web.sync();
    await phone.sync();
    expect(phone.pin.value, '3333333');

    await web.setPin('4444444'); // offline
    await phone.setPin('5555555');
    await phone.sync();
    await web.sync();
    await phone.sync();
    expect((web.pin.value, phone.pin.value), ('5555555', '5555555'));
  });

  test('settings from before this release: the first device to sync wins',
      () async {
    web.pin.value = '1111111';
    phone.pin.value = '2222222';
    await web.sync();
    await phone.sync();
    await web.sync();
    expect((web.pin.value, phone.pin.value), ('1111111', '1111111'));
  });

  test('a value the app filled in does not replace a chosen one', () async {
    phone.avatar
      ..value = 'default'
      ..initial = true;
    await phone.sync();
    expect(backend.puts, 0);
    web.avatar.value = 'mine';
    await web.sync();
    await phone.sync();
    expect(phone.avatar.value, 'mine');
  });

  test('a clock that is far ahead does not block later changes', () async {
    web.pin.value = '1111111';
    await web.storage.save(
      'cotton.setting.pin.changedAt.1',
      DateTime.now().toUtc().add(const Duration(days: 1)).toIso8601String(),
    );
    await web.sync();
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await phone.setPin('2222222');
    await phone.sync();
    await web.sync();
    expect(web.pin.value, '2222222');
  });

  test('a clock that is behind still makes the later change', () async {
    await web.setPin('1111111');
    await web.sync();
    await phone.sync();
    final ahead = DateTime.now().toUtc().add(const Duration(minutes: 3));
    await phone.storage.save(
      'cotton.setting.pin.changedAt.1',
      ahead.toIso8601String(),
    );
    await phone.setPin('2222222');
    expect(
      phone.storage.store['cotton.setting.pin.changedAt.1'],
      ahead.add(const Duration(milliseconds: 1)).toIso8601String(),
    );
  });

  test('a change made while the previous one is sent is sent as well',
      () async {
    await web.setPin('1111111');
    backend.beforePut = () async {
      backend.beforePut = null;
      await web.setPin('2222222');
    };
    await web.sync();
    await web.sync();
    await phone.sync();
    expect(phone.pin.value, '2222222');
  });

  test('a value that cannot be opened is kept until someone changes it',
      () async {
    await web.setPin('1111111');
    await web.sync(key: 9);
    phone.pin.value = '2222222'; // from before this release
    expect(await phone.sync(), isFalse);
    expect(phone.pin.value, '2222222');
    expect(backend.puts, 1);
    await phone.setPin('3333333');
    await phone.sync();
    expect(backend.puts, 2);
  });

  test('a value that makes no sense is ignored', () async {
    await web.setPin('nonsense');
    await web.sync();
    expect(await phone.sync(), isFalse);
    expect(phone.pin.value, isNull);
  });

  test('a value that could not be stored is fetched again', () async {
    await web.setPin('1111111');
    await web.sync();
    phone.pin.broken = true;
    expect(await phone.sync(), isFalse);
    phone.pin.broken = false;
    expect(await phone.sync(), isTrue);
    expect(phone.pin.value, '1111111');
  });

  test('a refused value is not sent over and over', () async {
    backend.refuse = 413;
    await web.setPin('1111111');
    await web.sync();
    await web.sync();
    expect(backend.puts, 1);

    backend.refuse = 503; // that one is worth another try
    await web.setPin('2222222');
    await expectLater(web.sync(), throwsA(isA<CottonApiException>()));
    backend.refuse = null;
    await web.sync();
    await phone.sync();
    expect(phone.pin.value, '2222222');
  });

  test('an older backend without settings is fine', () async {
    backend.old = true;
    await web.setPin('1111111');
    expect(await web.sync(), isFalse);
    backend.old = false;
    await web.sync();
    await phone.sync();
    expect(phone.pin.value, '1111111');
  });
}
