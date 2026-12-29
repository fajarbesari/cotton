/// Returns a date stored in the local database in UTC, or null when there is
/// none.
///
/// Older versions stored local times without a zone. The server reads such a
/// time in its own zone, which moved schedules by hours on other devices.
String? utcDate(Object? stored) => stored is String
    ? DateTime.tryParse(stored)?.toUtc().toIso8601String()
    : null;
