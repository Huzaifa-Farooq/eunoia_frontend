import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// The server could not be reached (no internet, server down, wrong Wi-Fi).
/// Messages that fail like this are queued and sent later; pages show their saved data.
class OfflineException implements Exception {
  const OfflineException();

  @override
  String toString() => "Exception: You're offline. Your message will be sent when you're back online.";
}

/// True for errors that mean "can't reach the server".
bool isNetworkError(Object e) =>
    e is OfflineException || e is SocketException || e is http.ClientException || e is TimeoutException;
