import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:protobuf/protobuf.dart' show GeneratedMessage;

import 'gen/iss/v1/position.pb.dart' as pb;
import 'position.dart';

const protobufContentType = 'application/x-protobuf';

/// Error thrown when server is unavailable.
class IssClientException implements Exception {
  IssClientException(this.message);

  final String message;

  @override
  String toString() => 'IssClientException: $message';
}

/// HTTP client for iss-tracker-server.
class IssClient {
  /// [httpClient] is injectable so tests do not need the network.
  IssClient(
    this.baseUrl, {
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 5),
  }) : _http = httpClient ?? http.Client();

  final Uri baseUrl;
  final Duration timeout;
  final http.Client _http;

  /// Calls `GET /healthz` and checks that the status is `ok`.
  Future<void> checkHealth() async {
    final health = await _getProto('/healthz', pb.HealthStatus.fromBuffer);
    if (health.status != 'ok') {
      throw IssClientException('/healthz: unexpected status: ${health.status}');
    }
  }

  /// Calls `GET /api/iss/position`.
  Future<Position> getPosition() async {
    const path = '/api/iss/position';
    final msg = await _getProto(path, pb.Position.fromBuffer);
    try {
      return Position.fromProto(msg);
    } on FormatException catch (e) {
      throw IssClientException('$path: invalid response: ${e.message}');
    }
  }

  void close() => _http.close();

  Future<T> _getProto<T extends GeneratedMessage>(
    String path,
    T Function(List<int>) decode,
  ) async {
    final uri = baseUrl.resolve(path);
    final http.Response resp;
    try {
      resp = await _http
          .get(uri, headers: {'Accept': protobufContentType})
          .timeout(timeout);
    } on Object catch (e) {
      throw IssClientException('$path: request failed: $e');
    }
    if (resp.statusCode != 200) {
      throw IssClientException('$path: HTTP status ${resp.statusCode}');
    }
    final contentType = resp.headers['content-type'] ?? '';
    if (!contentType.startsWith(protobufContentType)) {
      throw IssClientException(
        '$path: Content-Type "$contentType", expected "$protobufContentType"',
      );
    }
    try {
      return decode(Uint8List.fromList(resp.bodyBytes));
    } on Object catch (e) {
      throw IssClientException('$path: invalid protobuf: $e');
    }
  }
}
