import 'har_model.dart';

class RunMetadata {
  final DateTime ranAt;
  final int elapsedMs;
  final int exitCode;
  final int status;
  final String statusText;
  final String httpVersion;
  final List<HarHeader> headers;
  final String mimeType;
  final int size;
  final bool bodyExternalized;

  RunMetadata({
    required this.ranAt,
    required this.elapsedMs,
    required this.exitCode,
    required this.status,
    required this.statusText,
    this.httpVersion = 'HTTP/1.1',
    List<HarHeader>? headers,
    required this.mimeType,
    required this.size,
    required this.bodyExternalized,
  }) : headers = headers ?? [];

  Map<String, dynamic> toJson() => {
        'ranAt': ranAt.toUtc().toIso8601String(),
        'elapsedMs': elapsedMs,
        'exitCode': exitCode,
        'status': status,
        'statusText': statusText,
        'httpVersion': httpVersion,
        'headers': headers.map((h) => h.toJson()).toList(),
        'mimeType': mimeType,
        'size': size,
        'bodyExternalized': bodyExternalized,
      };

  factory RunMetadata.fromJson(Map<String, dynamic> json) {
    final headersList = json['headers'] as List? ?? [];
    return RunMetadata(
      ranAt: DateTime.tryParse(json['ranAt'] ?? '')?.toLocal() ?? DateTime.now(),
      elapsedMs: (json['elapsedMs'] ?? 0) as int,
      exitCode: (json['exitCode'] ?? 0) as int,
      status: (json['status'] ?? 0) as int,
      statusText: (json['statusText'] ?? '') as String,
      httpVersion: (json['httpVersion'] ?? 'HTTP/1.1') as String,
      headers: headersList.map((e) => HarHeader.fromJson(e)).toList(),
      mimeType: (json['mimeType'] ?? '') as String,
      size: (json['size'] ?? 0) as int,
      bodyExternalized: (json['bodyExternalized'] ?? false) as bool,
    );
  }

  HarResponse toHarResponse({String? inlineBody}) {
    return HarResponse(
      status: status,
      statusText: statusText,
      httpVersion: httpVersion,
      headers: headers,
      content: HarContent(
        size: size,
        mimeType: mimeType,
        text: inlineBody ?? '',
      ),
    );
  }
}

class RunRecord {
  final String timestamp;
  final RunMetadata metadata;

  RunRecord({required this.timestamp, required this.metadata});
}

class GlobalRunRecord {
  /// Relative path of the backing `.har` request file.
  final String requestRelativePath;
  final String timestamp;
  final RunMetadata metadata;

  GlobalRunRecord({
    required this.requestRelativePath,
    required this.timestamp,
    required this.metadata,
  });
}

