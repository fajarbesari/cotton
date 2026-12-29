import 'dart:convert';
import 'dart:typed_data';

import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/services/account_settings_sync.dart';
import 'package:cotton/core/utils/tokenize.dart';
import 'package:cotton/features/authentication/domain/models/auth_model.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/profile/domain/avatar_store.dart';
import 'package:cotton/services/secure_storage.dart';

/// The PIN that opens notes.
class PinSetting extends SyncedSetting {
  static const id = 'pin';

  // Looked up when needed: the service that owns this starts before a user is
  // known.
  UserModel get _users => locator<UserModel>();

  @override
  String get name => id;

  @override
  Future<List<int>?> read(int userId) async {
    final token = (await _users.getById(userId))?.pin?.pin;
    if (token == null || token.isEmpty) return null;
    final pin = await locator<SecureStorage>().read(
      await Tokenize.generate(token),
    );
    return pin == null ? null : utf8.encode(pin);
  }

  @override
  Future<void> write(int userId, List<int> value) async {
    final pin = utf8.decode(value);
    if (!RegExp(r'^\d{7}$').hasMatch(pin)) {
      throw const FormatException('not a PIN');
    }
    final user = await _users.getById(userId);
    if (user == null) throw StateError('no user $userId');
    await _users.createPin(pin, user);
  }
}

/// First and last name.
class NameSetting extends SyncedSetting {
  static const id = 'name';

  UserModel get _users => locator<UserModel>();

  @override
  String get name => id;

  @override
  Future<List<int>?> read(int userId) async {
    final user = await _users.getById(userId);
    if (user == null || (user.firstname == null && user.lastname == null)) {
      return null;
    }
    return utf8.encode(
      jsonEncode({'firstname': user.firstname, 'lastname': user.lastname}),
    );
  }

  @override
  Future<void> write(int userId, List<int> value) async {
    if (jsonDecode(utf8.decode(value)) case {
      'firstname': final String? firstname,
      'lastname': final String? lastname,
    }) {
      await _users.modifyName(
        id: userId,
        firstname: firstname,
        lastname: lastname,
      );
    } else {
      throw const FormatException('not a name');
    }
  }

  /// A new user is named after their email until they choose a name.
  @override
  Future<bool> isInitial(int userId) async {
    final user = await _users.getById(userId);
    return user != null &&
        user.firstname == AuthModel.displayName(user.login.username) &&
        (user.lastname ?? '').isEmpty;
  }
}

/// The profile picture.
class AvatarSetting extends SyncedSetting {
  static const id = 'avatar';

  @override
  String get name => id;

  @override
  Future<List<int>?> read(int userId) => AvatarStore(userId: userId).export();

  @override
  Future<void> write(int userId, List<int> value) =>
      AvatarStore(userId: userId).import(Uint8List.fromList(value));

  @override
  Future<bool> isInitial(int userId) async =>
      await AvatarStore(userId: userId).readValue() == AvatarStore.defaultAsset;
}
