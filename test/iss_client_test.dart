import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iss_tracker_client/iss_tracker_client.dart';
import 'package:iss_tracker_client/src/gen/iss/v1/position.pb.dart' as pb;
import 'package:protobuf/protobuf.dart' show GeneratedMessage;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';
import 'package:test/test.dart';

final positionMsg = pb.Position(
  latitude: 12.5,
  longitude: -45.25,
  altitudeKm: 420.1,
  velocityKph: 27600.0,
  visibility: 'daylight',
  timestamp: Timestamp.fromDateTime(DateTime.utc(2026, 12, 26, 11)),
);

http.Response protoResponse(GeneratedMessage msg, [int status = 200]) =>
    http.Response.bytes(
      msg.writeToBuffer(),
      status,
      headers: {'content-type': protobufContentType},
    );

http.Response healthOk() => protoResponse(pb.HealthStatus(status: 'ok'));

MockClient fakeServer({int healthStatus = 200, int positionStatus = 200}) =>
    MockClient((req) async {
      switch (req.url.path) {
        case '/healthz':
          return protoResponse(pb.HealthStatus(status: 'ok'), healthStatus);
        case '/api/iss/position':
          return protoResponse(positionMsg, positionStatus);
        default:
          return http.Response('not found', 404);
      }
    });

void main() {
  final base = Uri.parse('http://server:8080');

  group('IssClient', () {
    test('checkHealth succeeds on status ok', () async {
      await IssClient(base, httpClient: fakeServer()).checkHealth();
    });

    test('checkHealth fails on any other status', () async {
      final c = IssClient(
        base,
        httpClient: MockClient(
          (_) async => protoResponse(pb.HealthStatus(status: 'ko')),
        ),
      );
      await expectLater(c.checkHealth(), throwsA(isA<IssClientException>()));
    });

    test('checkHealth fails on HTTP 500', () async {
      final c = IssClient(base, httpClient: fakeServer(healthStatus: 500));
      await expectLater(c.checkHealth(), throwsA(isA<IssClientException>()));
    });

    test('getPosition decodes the response', () async {
      final pos = await IssClient(base, httpClient: fakeServer()).getPosition();
      expect(pos.latitude, 12.5);
      expect(pos.longitude, -45.25);
      expect(pos.altitudeKm, 420.1);
      expect(pos.velocityKph, 27600.0);
      expect(pos.visibility, 'daylight');
      expect(pos.timestamp, DateTime.utc(2026, 12, 26, 11));
      expect(pos.toString(), contains('visibility=daylight'));
    });

    test('getPosition fails on 502', () async {
      final c = IssClient(base, httpClient: fakeServer(positionStatus: 502));
      await expectLater(c.getPosition(), throwsA(isA<IssClientException>()));
    });

    test('getPosition fails when the timestamp is missing', () async {
      final c = IssClient(
        base,
        httpClient: MockClient(
          (_) async => protoResponse(pb.Position(latitude: 1)),
        ),
      );
      await expectLater(c.getPosition(), throwsA(isA<IssClientException>()));
    });

    test('sends Accept: application/x-protobuf', () async {
      String? accept;
      final c = IssClient(
        base,
        httpClient: MockClient((req) async {
          accept = req.headers['Accept'];
          return healthOk();
        }),
      );
      await c.checkHealth();
      expect(accept, protobufContentType);
    });

    test('fails on a wrong Content-Type (e.g. a JSON server)', () async {
      final c = IssClient(
        base,
        httpClient: MockClient(
          (_) async => http.Response(
            '{"status":"ok"}',
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      await expectLater(c.checkHealth(), throwsA(isA<IssClientException>()));
    });

    test('fails on a corrupted protobuf body', () async {
      final c = IssClient(
        base,
        httpClient: MockClient(
          (_) async => http.Response.bytes(
            [0xff, 0xff, 0xff],
            200,
            headers: {'content-type': protobufContentType},
          ),
        ),
      );
      await expectLater(c.checkHealth(), throwsA(isA<IssClientException>()));
    });

    test('fails cleanly on network errors', () async {
      final c = IssClient(
        base,
        httpClient: MockClient((_) async => throw http.ClientException('down')),
      );
      await expectLater(c.checkHealth(), throwsA(isA<IssClientException>()));
    });
  });

  group('runCli', () {
    late List<String> out;
    late List<String> err;

    setUp(() {
      out = [];
      err = [];
    });

    Future<int> run(
      List<String> args, {
      http.Client? client,
      Map<String, String> env = const {},
    }) => runCli(
      args,
      environment: env,
      httpClient: client ?? fakeServer(),
      out: out.add,
      err: err.add,
    );

    test('check (default) calls both endpoints', () async {
      expect(await run([]), 0);
      expect(out, hasLength(2));
      expect(out.first, startsWith('healthz: ok'));
      expect(out.last, startsWith('position:'));
    });

    test('health only', () async {
      expect(await run(['health']), 0);
      expect(out.single, startsWith('healthz: ok'));
    });

    test('position only', () async {
      expect(await run(['position']), 0);
      expect(out.single, startsWith('position:'));
    });

    test('reads ISS_SERVER_URL, --base-url takes precedence', () async {
      final seen = <Uri>[];
      final client = MockClient((req) async {
        seen.add(req.url);
        return healthOk();
      });
      await run(
        ['health'],
        client: client,
        env: {'ISS_SERVER_URL': 'http://env:1'},
      );
      await run(
        ['--base-url', 'http://flag:2', 'health'],
        client: client,
        env: {'ISS_SERVER_URL': 'http://env:1'},
      );
      expect(seen.map((u) => u.host), ['env', 'flag']);
    });

    test('exit code 1 on server failure', () async {
      expect(await run([], client: fakeServer(positionStatus: 502)), 1);
      expect(err.single, startsWith('FAILED'));
    });

    test('retries /healthz until it succeeds', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return protoResponse(
          pb.HealthStatus(status: 'ok'),
          calls < 3 ? 503 : 200,
        );
      });
      expect(
        await run([
          '--retries',
          '5',
          '--retry-delay-ms',
          '0',
          'health',
        ], client: client),
        0,
      );
      expect(calls, 3);
    });

    test('gives up after --retries attempts', () async {
      expect(
        await run([
          '--retries',
          '2',
          '--retry-delay-ms',
          '0',
          'health',
        ], client: fakeServer(healthStatus: 503)),
        1,
      );
    });

    test('--help renvoie 0', () async {
      expect(await run(['--help']), 0);
      expect(out.single, contains('Usage'));
    });

    for (final bad in [
      ['inconnue'],
      ['--nope'],
      ['--retries', 'x'],
      ['--base-url', 'not-a-url'],
    ]) {
      test('invalid arguments $bad -> 64', () async {
        expect(await run(bad), 64);
        expect(err, isNotEmpty);
      });
    }
  });
}
