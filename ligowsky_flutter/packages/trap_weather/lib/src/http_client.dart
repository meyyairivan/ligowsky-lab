// Port of Packages/TrapWeather/Sources/TrapWeather/HTTPClient.swift.
//
// The app's only network code (phase A7; `app/test/gate_test.dart` fails if a network API appears anywhere else).
// One API: Open-Meteo, REST, GET, JSON, no key. Names: Swift `HTTPClient` is [TrapHttpClient] here (dart:io already
// has an `HttpClient`), `URLSessionHTTPClient` is [IoHttpClient], `HTTPError` is [HttpError].

import 'dart:async';
import 'dart:typed_data';

import 'package:trap_core/trap_core.dart' show UserFacingError;
import 'package:trap_io/trap_io.dart' as io;

/// A request the app makes: a GET of [url], answered within [timeout].
final class Endpoint {
  /// A GET of [url].
  const Endpoint(this.url, {this.timeout = const Duration(seconds: 15)});

  /// What is asked for.
  final Uri url;

  /// How long one attempt may take (Swift: `timeoutIntervalForRequest` 15 s).
  final Duration timeout;

  /// The headers every request carries (Swift: `Endpoint.request`).
  static const headers = {'Accept': 'application/json', 'User-Agent': 'LIGOWSKY Android'};

  @override
  bool operator ==(Object other) => other is Endpoint && other.url == url && other.timeout == timeout;

  @override
  int get hashCode => Object.hash(url, timeout);
}

/// Why a request did not reach an answer (Swift: the `NSURLError` code of `HTTPError.transport`).
enum TransportFailure {
  /// No answer in time (`NSURLErrorTimedOut`).
  timedOut,

  /// The connection dropped mid-answer (`NSURLErrorNetworkConnectionLost`).
  connectionLost,

  /// The server could not be reached (`NSURLErrorCannotConnectToHost`).
  cannotConnect,

  /// No network, or the name could not be looked up (`NSURLErrorNotConnectedToInternet`).
  offline,

  /// Anything else (a TLS failure, a malformed answer).
  other,
}

/// A request that failed, in the shooter's words.
sealed class HttpError extends UserFacingError {
  const HttpError();

  /// The server answered with [code] outside 200–299.
  const factory HttpError.status(int code) = HttpStatusError;

  /// The answer was not HTTP.
  static const notHttp = HttpNotHttpError._();

  /// No answer: [failure] says why.
  const factory HttpError.transport(TransportFailure failure) = HttpTransportError;

  @override
  String get message => switch (this) {
    HttpStatusError(code: 429) => 'The weather service is busy.',
    HttpStatusError(:final code) when code >= 500 => 'The weather service is having trouble.',
    HttpStatusError() => 'The weather service refused the request.',
    HttpNotHttpError() || HttpTransportError() => 'Could not reach the weather service.',
  };

  @override
  String? get recovery => 'Check your connection, or type the values.';

  /// Worth a second try: timeouts, dropped connections, 5xx and 429. Never another 4xx, never "offline".
  bool get isTransient => switch (this) {
    HttpStatusError(:final code) => code >= 500 || code == 429,
    HttpTransportError(:final failure) => const {
      TransportFailure.timedOut,
      TransportFailure.connectionLost,
      TransportFailure.cannotConnect,
    }.contains(failure),
    HttpNotHttpError() => false,
  };
}

/// [HttpError.status].
final class HttpStatusError extends HttpError {
  /// The server's answer [code].
  const HttpStatusError(this.code);

  /// The HTTP status.
  final int code;

  @override
  bool operator ==(Object other) => other is HttpStatusError && other.code == code;

  @override
  int get hashCode => code.hashCode;
}

/// [HttpError.notHttp].
final class HttpNotHttpError extends HttpError {
  const HttpNotHttpError._();
}

/// [HttpError.transport].
final class HttpTransportError extends HttpError {
  /// No answer because of [failure].
  const HttpTransportError(this.failure);

  /// Why.
  final TransportFailure failure;

  @override
  bool operator ==(Object other) => other is HttpTransportError && other.failure == failure;

  @override
  int get hashCode => failure.hashCode;
}

/// Anything that can GET an [Endpoint] (Swift: `protocol HTTPClient`).
abstract interface class TrapHttpClient {
  /// The body of a 2xx answer; throws [HttpError] otherwise.
  Future<Uint8List> get(Endpoint endpoint);
}

/// One answer as the transport received it.
final class HttpReply {
  /// [status] and [body].
  const HttpReply(this.status, this.body);

  /// The HTTP status.
  final int status;

  /// The body.
  final Uint8List body;
}

/// Sends one GET and returns the answer, or throws [HttpError.transport]. [IoHttpClient.ioTransport] is the real one;
/// tests script their own (Swift: `StubURLProtocol`).
typedef HttpTransport = Future<HttpReply> Function(Uri url, Map<String, String> headers, Duration timeout);

/// GET with a small retry: up to [retries] more attempts for transient failures, 0.5 s then 1 s between them. GET is
/// idempotent, so a retry can never duplicate anything. Other errors return at once (Swift: `URLSessionHTTPClient`).
final class IoHttpClient implements TrapHttpClient {
  /// A client over [transport] (default: dart:io).
  IoHttpClient({HttpTransport? transport, this.retries = 2, Future<void> Function(Duration)? sleep})
    : _transport = transport ?? ioTransport,
      _sleep = sleep ?? Future<void>.delayed;

  /// Extra attempts for a transient failure.
  final int retries;
  final HttpTransport _transport;
  final Future<void> Function(Duration) _sleep;

  @override
  Future<Uint8List> get(Endpoint endpoint) async {
    var attempt = 0;
    while (true) {
      try {
        return await _once(endpoint);
      } on HttpError catch (e) {
        if (!e.isTransient || attempt >= retries) rethrow;
        attempt += 1;
        await _sleep(Duration(milliseconds: 500 * attempt));
      }
    }
  }

  Future<Uint8List> _once(Endpoint endpoint) async {
    final reply = await _transport(endpoint.url, Endpoint.headers, endpoint.timeout);
    if (reply.status < 200 || reply.status >= 300) throw HttpError.status(reply.status);
    return reply.body;
  }

  /// The real transport, like Swift's ephemeral session: a new dart:io client for each request (no cache, no
  /// cookies, nothing kept between requests), no waiting for a network, [timeout] per attempt and 20 s for the
  /// whole answer, no proxy from the environment.
  static Future<HttpReply> ioTransport(Uri url, Map<String, String> headers, Duration timeout) async {
    final client = io.HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = Duration.zero
      ..autoUncompress = true
      ..userAgent = headers['User-Agent'];
    try {
      final request = await client.getUrl(url).timeout(timeout);
      request
        ..followRedirects = false
        ..persistentConnection = false;
      headers.forEach((k, v) {
        if (k != 'User-Agent') request.headers.set(k, v);
      });
      final response = await request.close().timeout(timeout);
      final builder = BytesBuilder(copy: false);
      await response.forEach(builder.add).timeout(const Duration(seconds: 20));
      return HttpReply(response.statusCode, builder.takeBytes());
    } on TimeoutException {
      throw const HttpError.transport(TransportFailure.timedOut);
    } on io.SocketException catch (e) {
      throw HttpError.transport(transportFailureOf(e));
    } on io.HttpException {
      throw const HttpError.transport(TransportFailure.connectionLost);
    } on io.TlsException {
      throw const HttpError.transport(TransportFailure.other);
    } finally {
      client.close(force: true);
    }
  }

  /// What a socket error means for the retry (Swift reads the `URLError` code).
  static TransportFailure transportFailureOf(io.SocketException e) {
    final text = '${e.message} ${e.osError?.message ?? ''}'.toLowerCase();
    if (text.contains('host lookup') || text.contains('unreachable') || text.contains('no address')) {
      return TransportFailure.offline;
    }
    if (text.contains('refused') || text.contains('timed out')) return TransportFailure.cannotConnect;
    if (text.contains('reset') || text.contains('closed') || text.contains('broken pipe')) {
      return TransportFailure.connectionLost;
    }
    return TransportFailure.other;
  }
}
