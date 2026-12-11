// Twin of Packages/TrapWeather/Tests/TrapWeatherTests/HTTPClientTests.swift (6 tests, same names). Swift answers
// from a `URLProtocol` stub; here the transport is scripted the same way. One more test drives the real dart:io
// transport against a server on the loopback address, so the code that ships is run too.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_weather/trap_weather.dart';

/// Answers every request from a script (Swift: `StubURLProtocol`).
final class Stub {
  final script = <(int, String)>[];
  final failures = <TransportFailure>[];
  final requests = <({Uri url, Map<String, String> headers})>[];

  Future<HttpReply> call(Uri url, Map<String, String> headers, Duration timeout) async {
    requests.add((url: url, headers: headers));
    if (failures.isNotEmpty) throw HttpError.transport(failures.removeAt(0));
    final (status, body) = script.isEmpty ? (200, '') : script.removeAt(0);
    return HttpReply(status, Uint8List.fromList(utf8.encode(body)));
  }
}

void main() {
  late Stub stub;
  final sleeps = <Duration>[];
  IoHttpClient client({int retries = 2}) =>
      IoHttpClient(transport: stub.call, retries: retries, sleep: (d) async => sleeps.add(d));
  final x = Endpoint(Uri.parse('https://example.test/x'));

  setUp(() {
    stub = Stub();
    sleeps.clear();
  });

  test('testSuccessAndHeaders', () async {
    stub.script.add((200, '{"current":{"temperature_2m":20}}'));
    final data = await client().get(x);
    expect(OpenMeteoClient.parse(data).temperatureC, 20);
    expect(stub.requests.first.headers['Accept'], 'application/json');
    // Swift: cachePolicy .reloadIgnoringLocalCacheData. No conditional header, so nothing can come from a cache.
    expect(stub.requests.first.headers.keys, isNot(anyOf(contains('If-None-Match'), contains('If-Modified-Since'))));
  });

  test('testRetriesTransientThenSucceeds', () async {
    stub.script.addAll([(503, ''), (200, '{}')]);
    await client().get(x);
    expect(stub.requests, hasLength(2));
    expect(sleeps, [const Duration(milliseconds: 500)]);
  });

  test('testDoesNotRetryClientErrors', () async {
    stub.script.add((404, ''));
    await expectLater(client().get(x), throwsA(const HttpError.status(404)));
    expect(stub.requests, hasLength(1));
  });

  test('testGivesUpAfterRetries', () async {
    stub.script.addAll([(500, ''), (500, ''), (500, ''), (200, '')]);
    await expectLater(client().get(x), throwsA(const HttpError.status(500)));
    expect(stub.requests, hasLength(3));
    expect(sleeps, [const Duration(milliseconds: 500), const Duration(milliseconds: 1000)]);
  });

  test('testTransportErrorsMapAndRetry', () async {
    stub.failures.add(TransportFailure.timedOut);
    stub.script.add((200, '{}'));
    await client().get(x);
    expect(stub.requests, hasLength(2));
    expect(const HttpError.transport(TransportFailure.timedOut).isTransient, isTrue);
    expect(const HttpError.transport(TransportFailure.offline).isTransient, isFalse, reason: 'offline is not retried');
    expect(const HttpError.status(429).message, 'The weather service is busy.');
    // the socket errors dart:io reports, read the way Swift reads the URLError codes
    expect(
      IoHttpClient.transportFailureOf(const SocketException('Failed host lookup: api.open-meteo.com')),
      TransportFailure.offline,
    );
    expect(
      IoHttpClient.transportFailureOf(const SocketException('Connection refused', osError: OSError('refused', 111))),
      TransportFailure.cannotConnect,
    );
    expect(
      IoHttpClient.transportFailureOf(const SocketException('Connection reset by peer')),
      TransportFailure.connectionLost,
    );
    // the shooter reads a sentence, never the system's text
    expect(
      DisplayError.any(const HttpError.transport(TransportFailure.offline)).text,
      'Could not reach the weather service. Check your connection, or type the values.',
    );
  });

  test('testOpenMeteoThroughTheStub', () async {
    stub.script.add((
      200,
      '{"current":{"temperature_2m":27.2,"relative_humidity_2m":61,"precipitation":0.4,"weather_code":61,'
          '"cloud_cover":90,"wind_speed_10m":25}}',
    ));
    final s = await OpenMeteoClient(http: client(retries: 0)).current(latitude: 25, longitude: 55);
    expect(s.sky, Sky.rain);
    expect(s.wind, Wind.moderate);
    expect(stub.requests.first.url.host, 'api.open-meteo.com');
  });

  test('the dart:io transport against a loopback server: status, body, headers, and a timeout', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final seen = <HttpHeaders>[];
    server.listen((request) async {
      seen.add(request.headers);
      if (request.uri.path == '/slow') {
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      request.response.statusCode = request.uri.path == '/missing' ? 404 : 200;
      request.response.write('{"current":{"temperature_2m":21}}');
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));
    final base = 'http://127.0.0.1:${server.port}';
    final io = IoHttpClient(retries: 0);
    final data = await io.get(Endpoint(Uri.parse('$base/ok')));
    expect(OpenMeteoClient.parse(data).temperatureC, 21);
    expect(seen.single.value('accept'), 'application/json');
    expect(seen.single.value('user-agent'), 'LIGOWSKY Android');
    expect(seen.single.value('cookie'), isNull);
    await expectLater(io.get(Endpoint(Uri.parse('$base/missing'))), throwsA(const HttpError.status(404)));
    await expectLater(
      io.get(Endpoint(Uri.parse('$base/slow'), timeout: const Duration(milliseconds: 300))),
      throwsA(const HttpError.transport(TransportFailure.timedOut)),
    );
    // nothing listens on a closed port: refused, not "offline"
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    await expectLater(
      io.get(Endpoint(Uri.parse('http://127.0.0.1:$port/x'), timeout: const Duration(seconds: 2))),
      throwsA(isA<HttpTransportError>()),
    );
  });
}
