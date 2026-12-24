import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../services/os_notification_service.dart';

final osNotificationServiceProvider = Provider<OsNotificationService>((ref) {
  return OsNotificationService();
});
