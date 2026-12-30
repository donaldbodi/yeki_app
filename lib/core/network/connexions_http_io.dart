import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Mobile : connexions gardées ouvertes 90 s entre deux requêtes (au lieu
/// de 3 s par défaut dans Dio), voir `connexions_http.dart`. Le serveur
/// (Caddy) garde les siennes 5 minutes.
void configurerConnexions(Dio dio) {
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () => HttpClient()
      ..idleTimeout = const Duration(seconds: 90)
      ..maxConnectionsPerHost = 6,
  );
}
