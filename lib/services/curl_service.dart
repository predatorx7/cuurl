import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/har_model.dart';
import 'env_service.dart';

typedef CurlProgressCallback = void Function(int bytesReceived, int? totalBytes);

class CurlResult {
  final HarResponse harResponse;
  final String stdout;
  final String stderr;
  final int exitCode;
  final Duration elapsed;

  CurlResult({
    required this.harResponse,
    required this.stdout,
    required this.stderr,
    required this.exitCode,
    required this.elapsed,
  });
}

class CurlService {
  /// Builds a raw curl command list of arguments from a HarRequest.
  /// If [variables] is provided, `{{VAR}}` tokens are substituted first.
  List<String> _buildArgs(HarRequest request, {Map<String, String>? variables}) {
    String sub(String s) => variables == null ? s : EnvService.substitute(s, variables);

    final args = <String>['-s', '-v']; // silent, verbose (for response headers)

    if (request.method.toUpperCase() != 'GET') {
      args.addAll(['-X', request.method.toUpperCase()]);
    }

    for (var header in request.headers) {
      if (header.name.isNotEmpty) {
        args.addAll(['-H', '${sub(header.name)}: ${sub(header.value)}']);
      }
    }

    if (request.postData != null && request.postData!.text.isNotEmpty) {
      args.addAll(['-d', sub(request.postData!.text)]);
    }

    args.add(sub(request.url));

    return args;
  }

  /// Builds a string the user can copy and paste into their terminal.
  /// If [variables] is provided, values are substituted so the result is runnable.
  String buildCurlCommandString(HarRequest request, {Map<String, String>? variables}) {
    final args = _buildArgs(request, variables: variables);
    // Drop '-s' and '-v' from copy-paste; users usually want the core request.
    final cleanArgs = args.where((arg) => arg != '-s' && arg != '-v').toList();
    return "curl ${cleanArgs.map(_shQuote).join(' ')}";
  }

  static String _shQuote(String e) {
    if (e.isEmpty) return "''";
    // Safe characters don't need quoting.
    final safe = RegExp(r'^[A-Za-z0-9_\-./:=@%+,]+$');
    if (safe.hasMatch(e)) return e;
    final escaped = e.replaceAll("'", r"'\''");
    return "'$escaped'";
  }

  /// Executes the curl command. Substitutes variables if provided. If
  /// [onProgress] is supplied, it is called as bytes arrive on stdout; the
  /// second argument is the total body size if a Content-Length header has
  /// arrived on stderr, otherwise null.
  Future<CurlResult> execute(
    HarRequest request, {
    Map<String, String>? variables,
    CurlProgressCallback? onProgress,
  }) async {
    final args = _buildArgs(request, variables: variables);
    final started = DateTime.now();
    final process = await Process.start('curl', args);

    final bodyBuffer = BytesBuilder(copy: false);
    final stderrBuffer = StringBuffer();
    int? contentLength;
    final contentLengthRe = RegExp(
      r'<\s*Content-Length:\s*(\d+)',
      caseSensitive: false,
    );

    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();

    process.stdout.listen(
      (chunk) {
        bodyBuffer.add(chunk);
        onProgress?.call(bodyBuffer.length, contentLength);
      },
      onDone: () => stdoutDone.complete(),
      onError: (_) => stdoutDone.complete(),
    );

    process.stderr.transform(utf8.decoder).listen(
      (chunk) {
        stderrBuffer.write(chunk);
        if (contentLength == null) {
          final match = contentLengthRe.firstMatch(stderrBuffer.toString());
          if (match != null) {
            contentLength = int.tryParse(match.group(1)!);
            onProgress?.call(bodyBuffer.length, contentLength);
          }
        }
      },
      onDone: () => stderrDone.complete(),
      onError: (_) => stderrDone.complete(),
    );

    final exitCode = await process.exitCode;
    await Future.wait([stdoutDone.future, stderrDone.future]);
    final elapsed = DateTime.now().difference(started);

    final stdout = utf8.decode(bodyBuffer.takeBytes(), allowMalformed: true);
    final stderr = stderrBuffer.toString();

    int status = 0;
    String statusText = "";
    final responseHeaders = <HarHeader>[];

    final lines = stderr.split('\n');
    bool isReceivingHeaders = false;
    for (var line in lines) {
      if (line.startsWith('< HTTP/')) {
        isReceivingHeaders = true;
        // Shapes:
        //   '< HTTP/1.1 200 OK'        → ['<', 'HTTP/1.1', '200', 'OK']
        //   '< HTTP/2 200'             → ['<', 'HTTP/2', '200']        (no reason phrase)
        //   '< HTTP/1.1 500 Internal Server Error'
        final parts = line
            .replaceAll('\r', '')
            .trimRight()
            .split(RegExp(r'\s+'));
        if (parts.length >= 3) {
          status = int.tryParse(parts[2]) ?? 0;
          statusText = parts.length >= 4 ? parts.sublist(3).join(' ') : '';
        }
      } else if (isReceivingHeaders && line.startsWith('< ')) {
        final headerLine = line.substring(2).replaceAll('\r', '').trim();
        if (headerLine.isEmpty) {
          isReceivingHeaders = false;
        } else {
          final colonIdx = headerLine.indexOf(':');
          if (colonIdx != -1) {
            responseHeaders.add(HarHeader(
              name: headerLine.substring(0, colonIdx).trim(),
              value: headerLine.substring(colonIdx + 1).trim(),
            ));
          }
        }
      }
    }

    final String mimeType = responseHeaders
            .where((h) => h.name.toLowerCase() == 'content-type')
            .map((h) => h.value.split(';').first.trim())
            .firstOrNull ??
        'text/plain';

    final harResponse = HarResponse(
      status: status,
      statusText: statusText,
      headers: responseHeaders,
      content: HarContent(
        size: stdout.length,
        mimeType: mimeType,
        text: stdout,
      ),
    );

    return CurlResult(
      harResponse: harResponse,
      stdout: stdout,
      stderr: stderr,
      exitCode: exitCode,
      elapsed: elapsed,
    );
  }
}
