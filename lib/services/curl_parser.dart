import '../models/har_model.dart';

class CurlParseException implements Exception {
  final String message;
  CurlParseException(this.message);
  @override
  String toString() => 'CurlParseException: $message';
}

/// Parses a single `curl ...` command string into a HarRequest.
///
/// Supports commonly-used flags:
///   -X / --request             HTTP method
///   -H / --header              Header
///   -d / --data / --data-raw / --data-binary / --data-ascii / --data-urlencode   Body
///   -u / --user                Basic auth -> Authorization header
///   -A / --user-agent          User-Agent header
///   -e / --referer             Referer header
///   -b / --cookie              Cookie header
///   --url                      URL override
///   --json                     JSON body (sets content-type)
///   --compressed, -k / --insecure, -L / --location, -s / --silent, -v / --verbose  (ignored but accepted)
///   -G / --get                 Treats --data as query string
///
/// Line continuations (`\` at EOL) are stripped. Quoted strings (`'` / `"`) and
/// $'ANSI-C' strings are handled.
HarRequest parseCurl(String raw) {
  final cleaned = _stripLineContinuations(raw.trim());
  final tokens = _tokenize(cleaned);
  if (tokens.isEmpty) {
    throw CurlParseException('Empty command');
  }
  // Skip leading shell-y noise like `$ curl` or plain `curl`
  int i = 0;
  if (tokens[i] == r'$' || tokens[i] == '>') i++;
  if (i >= tokens.length || tokens[i].toLowerCase() != 'curl') {
    throw CurlParseException('Not a curl command (expected "curl" at start)');
  }
  i++;

  String method = 'GET';
  String? url;
  final headers = <HarHeader>[];
  final dataParts = <String>[];
  String? contentTypeOverride;
  bool asQueryString = false;

  String takeValue(String flag) {
    if (i >= tokens.length) {
      throw CurlParseException('$flag expects a value');
    }
    return tokens[i++];
  }

  // --flag=value style
  (String, String?) splitEq(String tok) {
    final idx = tok.indexOf('=');
    if (idx == -1) return (tok, null);
    return (tok.substring(0, idx), tok.substring(idx + 1));
  }

  while (i < tokens.length) {
    final tok = tokens[i++];

    if (tok.startsWith('--')) {
      final (name, inlineVal) = splitEq(tok);
      String nextVal() => inlineVal ?? takeValue(name);

      switch (name) {
        case '--request':
          method = nextVal().toUpperCase();
          break;
        case '--header':
          _addHeader(headers, nextVal());
          break;
        case '--data':
        case '--data-raw':
        case '--data-binary':
        case '--data-ascii':
          dataParts.add(nextVal());
          break;
        case '--data-urlencode':
          dataParts.add(nextVal()); // stored as-is; user can see literal
          break;
        case '--json':
          dataParts.add(nextVal());
          contentTypeOverride = 'application/json';
          if (!headers.any((h) => h.name.toLowerCase() == 'accept')) {
            headers.add(HarHeader(name: 'Accept', value: 'application/json'));
          }
          break;
        case '--url':
          url = nextVal();
          break;
        case '--user':
          final v = nextVal();
          headers.add(HarHeader(name: 'Authorization', value: 'Basic <base64($v)>'));
          break;
        case '--user-agent':
          headers.add(HarHeader(name: 'User-Agent', value: nextVal()));
          break;
        case '--referer':
          headers.add(HarHeader(name: 'Referer', value: nextVal()));
          break;
        case '--cookie':
          headers.add(HarHeader(name: 'Cookie', value: nextVal()));
          break;
        case '--get':
          asQueryString = true;
          break;
        // Silently accepted (no-op for us)
        case '--compressed':
        case '--insecure':
        case '--location':
        case '--location-trusted':
        case '--silent':
        case '--verbose':
        case '--fail':
        case '--show-error':
        case '--include':
        case '--head':
        case '--http1.1':
        case '--http2':
        case '--http3':
          break;
        default:
          // Unknown long option with a value-looking next token: try to skip one
          if (inlineVal == null &&
              i < tokens.length &&
              !_looksLikeFlag(tokens[i])) {
            i++;
          }
      }
      continue;
    }

    if (tok.startsWith('-') && tok.length > 1 && tok != '-') {
      // Could be clustered short flags (rare in curl usage) — handle one-at-a-time.
      final flag = tok.substring(0, 2);
      final attached = tok.length > 2 ? tok.substring(2) : null;
      String nextShort() => attached ?? takeValue(flag);

      switch (flag) {
        case '-X':
          method = nextShort().toUpperCase();
          break;
        case '-H':
          _addHeader(headers, nextShort());
          break;
        case '-d':
          dataParts.add(nextShort());
          break;
        case '-u':
          final v = nextShort();
          headers.add(HarHeader(name: 'Authorization', value: 'Basic <base64($v)>'));
          break;
        case '-A':
          headers.add(HarHeader(name: 'User-Agent', value: nextShort()));
          break;
        case '-e':
          headers.add(HarHeader(name: 'Referer', value: nextShort()));
          break;
        case '-b':
          headers.add(HarHeader(name: 'Cookie', value: nextShort()));
          break;
        case '-G':
          asQueryString = true;
          break;
        case '-I':
          method = 'HEAD';
          break;
        case '-k':
        case '-L':
        case '-s':
        case '-v':
        case '-i':
        case '-f':
          break;
        default:
          // Unknown short flag: if attached is null, greedily consume next token.
          if (attached == null &&
              i < tokens.length &&
              !_looksLikeFlag(tokens[i])) {
            i++;
          }
      }
      continue;
    }

    // Positional: treat as URL (last one wins)
    url = tok;
  }

  if (url == null || url.isEmpty) {
    throw CurlParseException('No URL found in command');
  }

  if (asQueryString && dataParts.isNotEmpty) {
    final qs = dataParts.join('&');
    url = url.contains('?') ? '$url&$qs' : '$url?$qs';
  }

  // If a body was given and user didn't force a method, curl defaults to POST.
  if (!asQueryString && dataParts.isNotEmpty && method == 'GET') {
    method = 'POST';
  }

  HarPostData? postData;
  if (!asQueryString && dataParts.isNotEmpty) {
    final body = dataParts.join('&');
    final ct = contentTypeOverride ??
        headers
            .firstWhere(
              (h) => h.name.toLowerCase() == 'content-type',
              orElse: () => HarHeader(name: '', value: ''),
            )
            .value
            .split(';')
            .first
            .trim();
    postData = HarPostData(
      mimeType: ct.isNotEmpty ? ct : 'text/plain',
      text: body,
    );
    // If Content-Type missing but user passed --json, reflect it in headers.
    if (contentTypeOverride != null &&
        !headers.any((h) => h.name.toLowerCase() == 'content-type')) {
      headers.add(HarHeader(name: 'Content-Type', value: contentTypeOverride));
    }
  }

  return HarRequest(
    method: method,
    url: url,
    headers: headers,
    postData: postData,
  );
}

/// Best-effort detection so we don't mistakenly parse a URL starting with "-".
bool _looksLikeFlag(String tok) => tok.startsWith('-') && tok.length > 1;

void _addHeader(List<HarHeader> headers, String raw) {
  final idx = raw.indexOf(':');
  if (idx == -1) {
    headers.add(HarHeader(name: raw.trim(), value: ''));
    return;
  }
  headers.add(HarHeader(
    name: raw.substring(0, idx).trim(),
    value: raw.substring(idx + 1).trim(),
  ));
}

String _stripLineContinuations(String s) {
  // Join lines ending with '\' continuation.
  final out = StringBuffer();
  final lines = s.split('\n');
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    while (line.endsWith('\\')) {
      line = line.substring(0, line.length - 1);
      if (i + 1 < lines.length) {
        i++;
        line += ' ${lines[i]}';
      } else {
        break;
      }
    }
    out.write(line);
    if (i + 1 < lines.length) out.write(' ');
  }
  return out.toString();
}

/// Simple shell-style tokenizer. Handles '', "", \-escapes inside "", and
/// $'...' ANSI-C-quoted strings.
List<String> _tokenize(String s) {
  final tokens = <String>[];
  final buf = StringBuffer();
  bool inSingle = false;
  bool inDouble = false;
  bool inAnsiC = false;
  bool tokenStarted = false;

  void flush() {
    if (tokenStarted) {
      tokens.add(buf.toString());
      buf.clear();
      tokenStarted = false;
    }
  }

  for (int i = 0; i < s.length; i++) {
    final c = s[i];

    if (inAnsiC) {
      if (c == r"'") {
        inAnsiC = false;
      } else if (c == r'\' && i + 1 < s.length) {
        final n = s[i + 1];
        i++;
        switch (n) {
          case 'n': buf.write('\n'); break;
          case 't': buf.write('\t'); break;
          case 'r': buf.write('\r'); break;
          case r'\': buf.write(r'\'); break;
          case r"'": buf.write(r"'"); break;
          case r'"': buf.write(r'"'); break;
          default: buf.write(n);
        }
      } else {
        buf.write(c);
      }
      continue;
    }

    if (inSingle) {
      if (c == "'") {
        inSingle = false;
      } else {
        buf.write(c);
      }
      continue;
    }

    if (inDouble) {
      if (c == '"') {
        inDouble = false;
      } else if (c == r'\' && i + 1 < s.length) {
        final n = s[i + 1];
        // In double quotes, only a subset of escapes apply.
        if (n == r'\' || n == r'"' || n == r'$' || n == '`' || n == '\n') {
          buf.write(n);
          i++;
        } else {
          buf.write(c);
        }
      } else {
        buf.write(c);
      }
      continue;
    }

    if (c == "'") {
      // Detect $'...'
      if (buf.toString().endsWith(r'$')) {
        // Remove the trailing $
        final cur = buf.toString();
        buf.clear();
        buf.write(cur.substring(0, cur.length - 1));
        inAnsiC = true;
        tokenStarted = true;
        continue;
      }
      inSingle = true;
      tokenStarted = true;
      continue;
    }
    if (c == '"') {
      inDouble = true;
      tokenStarted = true;
      continue;
    }
    if (c == r'\' && i + 1 < s.length) {
      buf.write(s[i + 1]);
      i++;
      tokenStarted = true;
      continue;
    }
    if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
      flush();
      continue;
    }
    buf.write(c);
    tokenStarted = true;
  }
  flush();
  return tokens;
}
