import 'package:intl/intl.dart';

extension DateTimeX on DateTime {
  String get formattedDate => DateFormat('EEEE, dd/MM/yyyy').format(this);
  String get formattedDateMonth => DateFormat("EEEE, d MMMM yyyy").format(this);

  String get formattedTime => DateFormat('hh:mm:ss a').format(this);

  String get formattedDayTime {
    if (hour < 12) return 'Morning';

    return 'Night';
  }
}
