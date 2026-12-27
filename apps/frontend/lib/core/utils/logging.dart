import 'package:flutter/foundation.dart';

class Logging {
  final String message;
  LoggingInfo? loggingInfo = LoggingInfo.debug;
  DateTime? logAt;

  Logging({required this.message, this.loggingInfo, this.logAt});

  factory Logging._msg({required String msg, LoggingInfo? loggingInfo}) =>
      Logging(message: msg, logAt: DateTime.now(), loggingInfo: loggingInfo);

  static void messages(
    String msg, [
    LoggingInfo? loggingInfo = LoggingInfo.debug,
  ]) => debugPrint(Logging._msg(msg: msg, loggingInfo: loggingInfo).toString());

  @override
  String toString() {
    return '[${loggingInfo?.name.toUpperCase()}] $message ${logAt?.toIso8601String()}';
  }
}

enum LoggingInfo { warning, debug, fail, success }
