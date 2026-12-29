import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/features/profile/domain/avatar_pick_registry.dart';
import 'package:cotton/features/profile/domain/avatar_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

class _Gallery implements ImagePicker {
  _Gallery(this.file);
  final XFile file;
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<XFile?>.value(file);
}

class _File implements XFile {
  _File(this.bytes);
  final Uint8List? bytes;
  @override
  String get path => '';
  @override
  Future<Uint8List> readAsBytes() async => bytes ?? (throw Exception('blocked'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AvatarPicker picker;

  setUp(() {
    picker = AvatarPicker();
    AvatarPickRegistry.clear();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    AvatarPickRegistry.clear();
  });

  group('pickFromCamera', () {
    test('returns null (never throws) on platforms without a camera', () async {
      for (final platform in [
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
        TargetPlatform.fuchsia,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(await picker.pickFromCamera(), isNull,
            reason: 'camera must be a safe no-op on $platform');
      }
    });

    test('returns null instead of throwing when no plugin is registered', () async {
      // VM tests have no image_picker implementation: an unsupported or
      // plugin-less platform must degrade to null, not crash.
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(await picker.pickFromCamera(), isNull);
    });
  });

  group('pickFromGallery', () {
    test('returns null instead of throwing when no plugin is registered', () async {
      expect(await picker.pickFromGallery(), isNull);
    });
  });

  group('pickFromFile', () {
    test('returns null instead of throwing when no plugin is registered', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(await picker.pickFromFile(), isNull);
    });
  });

  group('a chosen file', () {
    // Web and other sources without a path are read right away.
    Future<String?> pick(XFile file) =>
        AvatarPicker(imagePicker: _Gallery(file)).pickFromGallery();

    test('is kept for the preview', () async {
      final id = await pick(_File(Uint8List.fromList([1, 2, 3])));
      expect(AvatarPickRegistry.take(id!), [1, 2, 3]);
    });

    test('that cannot be read is reported instead of ignored', () async {
      await expectLater(pick(_File(null)), throwsA(isA<CottonException>()));
      await expectLater(pick(_File(Uint8List(0))), throwsA(isA<CottonException>()));
    });
  });

  group('AvatarPickRegistry', () {
    test('stores and consumes bytes once', () {
      final bytes = Uint8List.fromList([1, 2, 3]);
      final id = AvatarPickRegistry.put(bytes);

      expect(id, startsWith('cotton-pick:'));
      expect(AvatarPickRegistry.take(id), bytes);
      expect(AvatarPickRegistry.take(id), isNull, reason: 'single use');
    });

    test('take on a real path returns null', () {
      expect(AvatarPickRegistry.take('/some/real/path.jpg'), isNull);
    });
  });
}
