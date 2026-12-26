import 'dart:async';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;

import 'iss_client.dart';

const defaultBaseUrl = 'http://localhost:8080';

ArgParser buildParser() => ArgParser()
  ..addOption(
    'base-url',
    abbr: 'u',
    help: 'Server URL (falls back to \$ISS_SERVER_URL, then $defaultBaseUrl).',
  )
  ..addOption(
    'retries',
    defaultsTo: '0',
    help: 'Number of /healthz retries (to wait for the server to start).',
  )
  ..addOption(
    'retry-delay-ms',
    defaultsTo: '1000',
    help: 'Delay between two retries, in milliseconds.',
  )
  ..addFlag('help', abbr: 'h', negatable: false, help: 'Show this help.');

/// Testable CLI entry point. Returns the process exit code.
///
/// Commands: `health`, `position`, `check` (both, the default).
Future<int> runCli(
  List<String> arguments, {
  Map<String, String> environment = const {},
  http.Client? httpClient,
  void Function(String) out = print,
  void Function(String) err = print,
}) async {
  final parser = buildParser();
  final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (e) {
    err('${e.message}\n\n${_usage(parser)}');
    return 64;
  }
  if (args.flag('help')) {
    out(_usage(parser));
    return 0;
  }

  final command = args.rest.isEmpty ? 'check' : args.rest.first;
  if (!const {'health', 'position', 'check'}.contains(command)) {
    err('Unknown command: $command\n\n${_usage(parser)}');
    return 64;
  }

  final retries = int.tryParse(args.option('retries')!);
  final delayMs = int.tryParse(args.option('retry-delay-ms')!);
  if (retries == null || retries < 0 || delayMs == null || delayMs < 0) {
    err('--retries and --retry-delay-ms must be non-negative integers.');
    return 64;
  }

  final rawUrl =
      args.option('base-url') ??
      environment['ISS_SERVER_URL'] ??
      defaultBaseUrl;
  final baseUrl = Uri.tryParse(rawUrl);
  if (baseUrl == null || !baseUrl.hasScheme || baseUrl.host.isEmpty) {
    err('Invalid URL: $rawUrl');
    return 64;
  }

  final client = IssClient(baseUrl, httpClient: httpClient);
  try {
    if (command != 'position') {
      await _withRetries(
        client.checkHealth,
        retries,
        Duration(milliseconds: delayMs),
      );
      out('healthz: ok ($baseUrl)');
    }
    if (command != 'health') {
      final pos = await client.getPosition();
      out('position: $pos');
    }
    return 0;
  } on IssClientException catch (e) {
    err('FAILED ${e.message}');
    return 1;
  } finally {
    client.close();
  }
}

Future<void> _withRetries(
  Future<void> Function() action,
  int retries,
  Duration delay,
) async {
  for (var attempt = 0; ; attempt++) {
    try {
      return await action();
    } on IssClientException {
      if (attempt >= retries) rethrow;
      await Future<void>.delayed(delay);
    }
  }
}

String _usage(ArgParser parser) =>
    'Usage: iss_client [options] [health|position|check]\n\n${parser.usage}';
