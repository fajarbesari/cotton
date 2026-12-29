import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/features/profile/domain/avatar_compressor.dart';
import 'package:cotton/features/profile/domain/avatar_pick_registry.dart';
import 'package:cotton/features/profile/domain/avatar_store.dart';
import 'package:cotton/features/profile/domain/avatar_store_platform_io.dart';
import 'package:cotton/services/preferences.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

class FakePreferences implements Preferences {
  final Map<String, String> store = {};

  @override
  Future<bool> delete(String key) async {
    store.remove(key);
    return true;
  }

  @override
  Future<String?> get(String key) async => store[key];

  @override
  Future<bool> send(String key, String value) async {
    store[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory tempDir;
  late FakePreferences prefs;
  late AvatarStore store;

  Directory avatarsDir() => Directory('${tempDir.path}${Platform.pathSeparator}avatars');

  List<File> storedFiles() => avatarsDir().existsSync()
      ? avatarsDir().listSync().whereType<File>().toList()
      : <File>[];

  /// Deterministic gradient/noise image as JPEG source bytes.
  Uint8List sourceJpeg({int width = 1600, int height = 1200, int seed = 7}) {
    final image = img.Image(width: width, height: height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        image.setPixelRgba(
          x,
          y,
          (x * 3 + seed + (y % 17)) % 256,
          (y * 5 + seed) % 256,
          (x + y + seed) % 256,
          255,
        );
      }
    }
    return img.encodeJpg(image, quality: 92);
  }

  Uint8List sourcePngWithAlpha({int width = 300, int height = 300}) {
    final image = img.Image(width: width, height: height, numChannels: 4);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        // Left half fully transparent, right half opaque.
        final alpha = x < width ~/ 2 ? 0 : 255;
        image.setPixelRgba(x, y, 200, 30, 60, alpha);
      }
    }
    return img.encodePng(image);
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cotton_avatar_store_test');
    prefs = FakePreferences();
    store = AvatarStore(
      preferences: prefs,
      platform: AvatarStorePlatformImpl(supportDirectory: () async => tempDir),
    );
    AvatarPickRegistry.clear();
  });

  tearDown(() async {
    AvatarPickRegistry.clear();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Temp cleanup is best effort.
    }
  });

  group('resolve (legacy asset vs local file)', () {
    test('legacy asset value resolves to AssetImage', () async {
      final resolved = await store.resolve('assets/avatars/avatar_5.png');
      expect(resolved, isA<AssetImage>());
      expect((resolved! as AssetImage).assetName, 'assets/avatars/avatar_5.png');
    });

    test('unknown value shape resolves to null', () async {
      expect(await store.resolve('secret-key-or-junk'), isNull);
      expect(await store.resolve(''), isNull);
      expect(await store.resolve('avatars/'), isNull);
    });

    test('file value with a missing file resolves to null', () async {
      expect(await store.resolve('avatars/does-not-exist.jpg'), isNull);
    });

    test('saved file value resolves to FileImage pointing at the file',
        () async {
      final value = await store.saveFromBytes(sourceJpeg(width: 64, height: 64));
      final resolved = await store.resolve(value);

      expect(resolved, isA<FileImage>());
      final file = (resolved! as FileImage).file;
      expect(file.existsSync(), isTrue);
      expect(file.path, contains('${Platform.pathSeparator}avatars${Platform.pathSeparator}'));
      expect(file.path, endsWith('.jpg'));
    });

    test('resolveCurrent reads whatever is persisted', () async {
      expect(await store.resolveCurrent(), isNull);

      prefs.store[AvatarStore.profileImageKey] = 'assets/avatars/avatar_2.png';
      final resolved = await store.resolveCurrent();
      expect(resolved, isA<AssetImage>());
      expect((resolved! as AssetImage).assetName, 'assets/avatars/avatar_2.png');
    });
  });

  group('save (compress + persist + cleanup)', () {
    test('stores a bounded, resized JPEG and persists the relative value',
        () async {
      final value = await store.saveFromBytes(sourceJpeg());

      expect(AvatarStore.isFileValue(value), isTrue);
      expect(value, endsWith('.jpg'));
      expect(prefs.store[AvatarStore.profileImageKey], value);

      final files = storedFiles();
      expect(files, hasLength(1));
      expect(files.single.path, endsWith(AvatarStore.fileNameOf(value)!));

      final bytes = await files.single.readAsBytes();
      expect(bytes.length, lessThan(200 * 1024), reason: 'must stay under 200KB');

      final decoded = img.decodeImage(bytes)!;
      expect(decoded.width, lessThanOrEqualTo(512));
      expect(decoded.height, lessThanOrEqualTo(512));
      expect(decoded.width >= decoded.height ? decoded.width : decoded.height,
          512, reason: 'longest side capped at 512');
    });

    test('replacing an avatar deletes the previous stored file', () async {
      final first = await store.saveFromBytes(sourceJpeg(width: 80, height: 80));
      expect(storedFiles(), hasLength(1));

      final second = await store.saveFromBytes(sourceJpeg(width: 90, height: 90));
      expect(storedFiles(), hasLength(1), reason: 'old file must not pile up');

      final files = storedFiles();
      expect(files.single.path, endsWith(AvatarStore.fileNameOf(second)!));
      expect(await store.resolve(first), isNull, reason: 'old value gone');
      expect(await store.resolve(second), isA<FileImage>());
    });

    test('switching back to a preset cleans the custom file', () async {
      final value = await store.saveFromBytes(sourceJpeg(width: 64, height: 64));
      expect(storedFiles(), hasLength(1));

      await store.writeValue('assets/avatars/avatar_3.png');

      expect(storedFiles(), isEmpty, reason: 'custom file cleaned on preset');
      expect(prefs.store[AvatarStore.profileImageKey],
          'assets/avatars/avatar_3.png');
      expect(await store.resolve(value), isNull);
      final resolved = await store.resolveCurrent();
      expect(resolved, isA<AssetImage>());
    });

    test('reset to default behaves like writing the default asset', () async {
      await store.saveFromBytes(sourceJpeg(width: 64, height: 64));
      expect(storedFiles(), hasLength(1));

      await store.writeValue(AvatarStore.defaultAsset);

      expect(storedFiles(), isEmpty);
      expect(prefs.store[AvatarStore.profileImageKey], AvatarStore.defaultAsset);
      final resolved = await store.resolveCurrent();
      expect((resolved! as AssetImage).assetName, AvatarStore.defaultAsset);
    });

    test('refuses to persist unknown value shapes', () async {
      await expectLater(
        store.writeValue('not-a-valid-avatar-value'),
        throwsA(isA<CottonException>()),
      );
    });

    test('keeps other preference keys untouched', () async {
      prefs.store['SECRET_KEY'] = 'do-not-touch';
      await store.saveFromBytes(sourceJpeg(width: 64, height: 64));

      expect(prefs.store['SECRET_KEY'], 'do-not-touch');
      expect(prefs.store[AvatarStore.profileImageKey], startsWith('avatars/'));
    });
  });

  group('saveFromSource', () {
    test('reads a real source file', () async {
      final source = File('${tempDir.path}${Platform.pathSeparator}source.jpg');
      await source.writeAsBytes(sourceJpeg(width: 100, height: 100));

      final value = await store.saveFromSource(source.path);
      expect(AvatarStore.isFileValue(value), isTrue);
      expect(storedFiles(), hasLength(1));
    });

    test('throws a clear CottonException for a missing source path', () async {
      final missing = '${tempDir.path}${Platform.pathSeparator}nope.jpg';
      await expectLater(
        store.saveFromSource(missing),
        throwsA(isA<CottonException>().having(
          (e) => e.message,
          'message',
          contains('does not exist'),
        )),
      );
      expect(prefs.store[AvatarStore.profileImageKey], isNull,
          reason: 'failed save must not persist anything');
      expect(storedFiles(), isEmpty);
    });

    test('throws a clear CottonException for undecodable bytes', () async {
      final junk = File('${tempDir.path}${Platform.pathSeparator}junk.bin');
      await junk.writeAsBytes(Uint8List.fromList([1, 2, 3, 4, 5]));

      await expectLater(
        store.saveFromSource(junk.path),
        throwsA(isA<CottonException>()),
      );
      expect(prefs.store[AvatarStore.profileImageKey], isNull);
    });

    test('consumes registry-held bytes (web-style path-less pick)', () async {
      final id = AvatarPickRegistry.put(sourceJpeg(width: 70, height: 70));

      final value = await store.saveFromSource(id);
      expect(AvatarStore.isFileValue(value), isTrue);
      expect(AvatarStore.isFileValue(id), isFalse);
      expect(AvatarPickRegistry.take(id), isNull,
          reason: 'registry entry consumed after use');
      expect(storedFiles(), hasLength(1));
    });
  });

  group('users and devices', () {
    AvatarStore storeOf(int userId) => AvatarStore(
      userId: userId,
      preferences: prefs,
      platform: AvatarStorePlatformImpl(supportDirectory: () async => tempDir),
    );

    test('the avatar of an earlier release goes to the first user', () async {
      prefs.store[AvatarStore.profileImageKey] = 'assets/avatars/avatar_5.png';
      expect(await storeOf(1).readValue(), 'assets/avatars/avatar_5.png');
      expect(await storeOf(2).readValue(), isNull);
      expect(await storeOf(1).readValue(), 'assets/avatars/avatar_5.png');
    });

    test('replacing an avatar leaves the one of another user', () async {
      final other = await storeOf(2).saveFromBytes(sourceJpeg(width: 64));
      await storeOf(1).saveFromBytes(sourceJpeg(width: 64));
      await storeOf(1).writeValue(AvatarStore.defaultAsset);
      expect(storedFiles(), hasLength(1));
      expect(await storeOf(2).resolve(other), isA<FileImage>());
    });

    test('a preset and a picture arrive unchanged', () async {
      expect(await storeOf(1).export(), isNull);
      await storeOf(1).writeValue('assets/avatars/avatar_6.png');
      await storeOf(2).import(
        Uint8List.fromList((await storeOf(1).export())!),
      );
      expect(await storeOf(2).readValue(), 'assets/avatars/avatar_6.png');

      for (final picture in [sourceJpeg(), sourcePngWithAlpha()]) {
        await storeOf(1).saveFromBytes(picture);
        await storeOf(2).import(
          Uint8List.fromList((await storeOf(1).export())!),
        );
        expect(await storeOf(2).export(), await storeOf(1).export());
      }
      expect(storedFiles(), hasLength(2), reason: 'old pictures are removed');
    });

    test('a picture always fits into a request', () async {
      // Noise compresses worst, and with transparency it stays a PNG.
      final random = Random(1);
      final noise = img.Image(width: 700, height: 700, numChannels: 4);
      for (final pixel in noise) {
        pixel.setRgba(
          random.nextInt(256),
          random.nextInt(256),
          random.nextInt(256),
          random.nextInt(256),
        );
      }
      await storeOf(1).saveFromBytes(img.encodePng(noise));
      final small = (await storeOf(1).export())!;
      expect(small.length, lessThan(AvatarCompressor.targetBytes + 10));

      // Written by a release without that limit.
      final name = AvatarStore.fileNameOf((await storeOf(1).readValue())!)!;
      final file = File('${avatarsDir().path}/$name');
      final large = img.encodePng(img.copyResize(noise, width: 512));
      expect(large.length, greaterThan(AvatarCompressor.targetBytes));
      await file.writeAsBytes(large);
      expect(
        (await storeOf(1).export())!.length,
        lessThan(AvatarCompressor.targetBytes + 10),
      );
    });

    test('what is not an avatar is refused', () async {
      final huge = img.encodePng(img.Image(width: 2000, height: 10));
      for (final bad in [
        utf8.encode('no kind'),
        utf8.encode('asset\nassets/avatars/../secret.png'),
        utf8.encode('svg\n<svg/>'),
        utf8.encode('jpg\nnot a picture'),
        [...utf8.encode('png\n'), ...huge],
      ]) {
        await expectLater(
          storeOf(1).import(Uint8List.fromList(bad)),
          throwsFormatException,
        );
      }
      expect(await storeOf(1).readValue(), isNull);
      expect(storedFiles(), isEmpty);
    });
  });

  group('compression details', () {
    test('keeps transparency as PNG', () async {
      final value = await store.saveFromBytes(sourcePngWithAlpha());
      expect(value, endsWith('.png'));

      final bytes = await File(
        '${avatarsDir().path}${Platform.pathSeparator}${AvatarStore.fileNameOf(value)!}',
      ).readAsBytes();
      final decoded = img.decodeImage(bytes)!;
      expect(decoded.hasAlpha, isTrue);
      var transparent = false;
      for (final pixel in decoded) {
        if (pixel.a < 255) {
          transparent = true;
          break;
        }
      }
      expect(transparent, isTrue, reason: 'alpha channel preserved');
    });

    test('does not upscale small images', () async {
      final value = await store.saveFromBytes(sourceJpeg(width: 64, height: 48));
      final bytes = await File(
        '${avatarsDir().path}${Platform.pathSeparator}${AvatarStore.fileNameOf(value)!}',
      ).readAsBytes();
      final decoded = img.decodeImage(bytes)!;
      expect(decoded.width, 64);
      expect(decoded.height, 48);
    });

    test('non-image bytes are rejected with CottonException', () async {
      await expectLater(
        store.saveFromBytes(Uint8List.fromList([9, 9])),
        throwsA(isA<CottonException>()),
      );
      expect(prefs.store[AvatarStore.profileImageKey], isNull);
    });
  });
}
