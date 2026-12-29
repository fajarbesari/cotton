import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:cotton/core/services/key_envelope_service.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:flutter/foundation.dart';

/// Something of a user, other than notes, that follows them to other devices.
abstract class SyncedSetting {
  /// The name the backend knows it by.
  String get name;

  /// The value of the local user [userId], or null when it was never set.
  Future<List<int>?> read(int userId);

  /// Stores a value from another device. Throws a [FormatException] when it
  /// makes no sense.
  Future<void> write(int userId, List<int> value);

  /// Whether the value is only what the app itself filled in. Such a value does
  /// not replace the one of another device.
  Future<bool> isInitial(int userId) async => false;
}

/// Keeps profile settings the same on all devices of an account.
///
/// Values are encrypted with the account key (AMK) before they are sent, so the
/// backend cannot read them. The last change wins.
class AccountSettingsSync {
  AccountSettingsSync(
    this._api,
    this._storage,
    this._keyEnvelope,
    this._settings,
  );

  final CottonApiClient _api;
  final SecureStorage _storage;
  final KeyEnvelopeService _keyEnvelope;
  final List<SyncedSetting> _settings;

  static String _context(String name) => 'cotton.setting.$name';

  // When the value on this device was made, here or elsewhere.
  static String _kChangedAt(String name, int userId) =>
      'cotton.setting.$name.changedAt.$userId';

  /// Notes that the user changed a setting here. Call it once that is saved.
  Future<void> markChanged(int userId, String name) async {
    final key = _kChangedAt(name, userId);
    var at = DateTime.now().toUtc();
    // Later than the value it replaces, also when this clock runs behind.
    final previous = await _date(key);
    if (previous != null && !at.isAfter(previous)) {
      at = previous.add(const Duration(milliseconds: 1));
    }
    await _storage.save(key, at.toIso8601String());
  }

  /// Fetches and sends changes. Returns whether something changed here.
  ///
  /// [scoped] makes a storage key belong to the account that is signed in.
  Future<bool> sync({
    required int userId,
    required List<int> amk,
    required String Function(String key) scoped,
  }) async {
    if (_settings.isEmpty) return false;
    final revisionKey = scoped('cotton.settings.revision');
    // The version of a setting that the backend is known to have.
    String seenKey(String name) => scoped('cotton.setting.$name.seenAt');

    final revision = int.tryParse(await _storage.read(revisionKey) ?? '') ?? 0;
    final data = await _api.getSettings(after: revision);
    if (data == null) return false;

    var applied = false;
    final failed = <String>{};
    for (final raw in (data['items'] as List).whereType<Map>()) {
      final item = Map<String, dynamic>.from(raw);
      final remoteAt = DateTime.parse(item['updatedAt'] as String).toUtc();
      final setting = _settings
          .where((setting) => setting.name == item['name'])
          .firstOrNull;
      if (setting == null) continue; // from a newer version of the app
      final changedAt = await _date(_kChangedAt(setting.name, userId));
      if (changedAt == null || remoteAt.isAfter(changedAt)) {
        try {
          await setting.write(userId, await _open(setting.name, item, amk));
          await _storage.save(
            _kChangedAt(setting.name, userId),
            remoteAt.toIso8601String(),
          );
          applied = true;
        } on FormatException catch (e) {
          // It will not get better by trying again. A later change, here or
          // elsewhere, replaces it.
          debugPrint('[CottonSync] setting ${setting.name}: ${e.message}');
        } catch (e) {
          debugPrint('[CottonSync] setting ${setting.name}: ${e.runtimeType}');
          failed.add(setting.name);
          continue;
        }
      }
      await _storage.save(seenKey(setting.name), remoteAt.toIso8601String());
    }
    // What could not be stored is fetched again the next time.
    var known = revision;
    if (failed.isEmpty) {
      known = (data['revision'] as num).toInt();
      if (known != revision) await _storage.save(revisionKey, '$known');
    }

    for (final setting in _settings) {
      if (failed.contains(setting.name)) continue;
      final key = _kChangedAt(setting.name, userId);
      final seenAt = await _date(seenKey(setting.name));
      var changedAt = await _date(key);
      if (changedAt == null) {
        // Set before settings were synced, or not at all.
        if (seenAt != null || await setting.isInitial(userId)) continue;
        if (await setting.read(userId) == null) continue;
        await markChanged(userId, setting.name);
        changedAt = await _date(key);
      }
      if (changedAt == null) continue;
      if (seenAt != null && !changedAt.isAfter(seenAt)) continue;
      final value = await setting.read(userId);
      if (value == null) continue;

      final sealed = await _keyEnvelope.seal(
        plainBytes: value,
        amkBytes: amk,
        context: _context(setting.name),
      );
      final ({Map<String, dynamic> item, bool accepted}) result;
      try {
        result = await _api.putSetting(setting.name, {
          ...sealed.toJson(),
          'updatedAt': changedAt.toIso8601String(),
        });
      } on CottonApiException catch (e) {
        if (e.statusCode != 400 && e.statusCode != 413) rethrow;
        // Refused as it is, so wait for the next change.
        debugPrint('[CottonSync] setting ${setting.name} refused: $e');
        await _storage.save(
          seenKey(setting.name),
          changedAt.toIso8601String(),
        );
        continue;
      }
      // Otherwise another device was faster; the next sync fetches its value.
      if (!result.accepted) continue;

      // The backend corrects the time of a clock that runs ahead. Follow it, or
      // later changes elsewhere would seem older than this one.
      final stored = DateTime.parse(
        result.item['updatedAt'] as String,
      ).toUtc();
      if (await _date(key) == changedAt) {
        await _storage.save(key, stored.toIso8601String());
      }
      await _storage.save(seenKey(setting.name), stored.toIso8601String());
      final now = (result.item['revision'] as num).toInt();
      if (failed.isEmpty && now == known + 1) {
        known = now; // nothing else changed, so no need to fetch it back
        await _storage.save(revisionKey, '$known');
      }
    }
    return applied;
  }

  Future<List<int>> _open(
    String name,
    Map<String, dynamic> item,
    List<int> amk,
  ) async {
    final sealed = WrappedBlob.fromJson(item);
    if (sealed == null) throw const FormatException('incomplete');
    try {
      return await _keyEnvelope.open(
        sealed: sealed,
        amkBytes: amk,
        context: _context(name),
      );
    } catch (_) {
      throw const FormatException('cannot be decrypted');
    }
  }

  Future<DateTime?> _date(String key) async =>
      DateTime.tryParse(await _storage.read(key) ?? '')?.toUtc();
}
