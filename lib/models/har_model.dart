import 'package:uuid/uuid.dart';

class HarLog {
  HarLogData log;

  HarLog({required this.log});

  factory HarLog.fromJson(Map<String, dynamic> json) {
    return HarLog(
      log: HarLogData.fromJson(json['log'] ?? {}),
    );
  }

  Map<String, dynamic> toJson() => {
        'log': log.toJson(),
      };
}

class HarLogData {
  String version;
  Map<String, dynamic> creator;
  List<HarEntry> entries;

  HarLogData({
    this.version = "1.2",
    Map<String, dynamic>? creator,
    List<HarEntry>? entries,
  })  : creator = creator ?? {"name": "cuurl", "version": "0.1.0"},
        entries = entries ?? [];

  factory HarLogData.fromJson(Map<String, dynamic> json) {
    var entriesList = json['entries'] as List? ?? [];
    return HarLogData(
      version: json['version'] ?? "1.2",
      creator: json['creator'] ?? {"name": "cuurl", "version": "0.1.0"},
      entries: entriesList.map((e) => HarEntry.fromJson(e)).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'creator': creator,
        'entries': entries.map((e) => e.toJson()).toList(),
      };
}

class HarEntry {
  String startedDateTime;
  double time;
  HarRequest request;
  HarResponse? response;
  String comment; // We use comment to store the unique UI id

  HarEntry({
    required this.startedDateTime,
    this.time = 0.0,
    required this.request,
    this.response,
    String? comment,
  }) : comment = comment ?? const Uuid().v4();

  factory HarEntry.fromJson(Map<String, dynamic> json) {
    return HarEntry(
      startedDateTime: json['startedDateTime'] ?? DateTime.now().toUtc().toIso8601String(),
      time: (json['time'] ?? 0.0).toDouble(),
      request: HarRequest.fromJson(json['request'] ?? {}),
      response: json['response'] != null ? HarResponse.fromJson(json['response']) : null,
      comment: json['comment'] ?? const Uuid().v4(),
    );
  }

  Map<String, dynamic> toJson() => {
        'startedDateTime': startedDateTime,
        'time': time,
        'request': request.toJson(),
        if (response != null) 'response': response!.toJson(),
        'comment': comment,
      };

  HarEntry copy() {
    return HarEntry(
      startedDateTime: DateTime.now().toUtc().toIso8601String(),
      time: 0.0,
      request: request.copy(),
      response: null,
      comment: const Uuid().v4(), // New ID for the copy
    );
  }
}

class HarRequest {
  String method;
  String url;
  String httpVersion;
  List<HarHeader> headers;
  List<HarQueryString> queryString;
  HarPostData? postData;
  int headersSize;
  int bodySize;

  HarRequest({
    required this.method,
    required this.url,
    this.httpVersion = "HTTP/1.1",
    List<HarHeader>? headers,
    List<HarQueryString>? queryString,
    this.postData,
    this.headersSize = -1,
    this.bodySize = -1,
  })  : headers = headers ?? [],
        queryString = queryString ?? [];

  factory HarRequest.fromJson(Map<String, dynamic> json) {
    var headersList = json['headers'] as List? ?? [];
    var queryStringList = json['queryString'] as List? ?? [];
    return HarRequest(
      method: json['method'] ?? 'GET',
      url: json['url'] ?? '',
      httpVersion: json['httpVersion'] ?? "HTTP/1.1",
      headers: headersList.map((e) => HarHeader.fromJson(e)).toList(),
      queryString: queryStringList.map((e) => HarQueryString.fromJson(e)).toList(),
      postData: json['postData'] != null ? HarPostData.fromJson(json['postData']) : null,
      headersSize: json['headersSize'] ?? -1,
      bodySize: json['bodySize'] ?? -1,
    );
  }

  Map<String, dynamic> toJson() => {
        'method': method,
        'url': url,
        'httpVersion': httpVersion,
        'headers': headers.map((e) => e.toJson()).toList(),
        'queryString': queryString.map((e) => e.toJson()).toList(),
        if (postData != null) 'postData': postData!.toJson(),
        'headersSize': headersSize,
        'bodySize': bodySize,
      };

  HarRequest copy() {
    return HarRequest(
      method: method,
      url: url,
      httpVersion: httpVersion,
      headers: headers.map((e) => HarHeader(name: e.name, value: e.value)).toList(),
      queryString: queryString.map((e) => HarQueryString(name: e.name, value: e.value)).toList(),
      postData: postData != null ? HarPostData(mimeType: postData!.mimeType, text: postData!.text) : null,
    );
  }
}

class HarHeader {
  String name;
  String value;

  HarHeader({required this.name, required this.value});

  factory HarHeader.fromJson(Map<String, dynamic> json) {
    return HarHeader(
      name: json['name'] ?? '',
      value: json['value'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'value': value,
      };
}

class HarQueryString {
  String name;
  String value;

  HarQueryString({required this.name, required this.value});

  factory HarQueryString.fromJson(Map<String, dynamic> json) {
    return HarQueryString(
      name: json['name'] ?? '',
      value: json['value'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'value': value,
      };
}

class HarPostData {
  String mimeType;
  String text;

  HarPostData({required this.mimeType, required this.text});

  factory HarPostData.fromJson(Map<String, dynamic> json) {
    return HarPostData(
      mimeType: json['mimeType'] ?? '',
      text: json['text'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'mimeType': mimeType,
        'text': text,
      };
}

class HarResponse {
  int status;
  String statusText;
  String httpVersion;
  List<HarHeader> headers;
  HarContent content;
  String redirectURL;
  int headersSize;
  int bodySize;

  HarResponse({
    required this.status,
    required this.statusText,
    this.httpVersion = "HTTP/1.1",
    List<HarHeader>? headers,
    required this.content,
    this.redirectURL = "",
    this.headersSize = -1,
    this.bodySize = -1,
  }) : headers = headers ?? [];

  factory HarResponse.fromJson(Map<String, dynamic> json) {
    var headersList = json['headers'] as List? ?? [];
    return HarResponse(
      status: json['status'] ?? 0,
      statusText: json['statusText'] ?? '',
      httpVersion: json['httpVersion'] ?? "HTTP/1.1",
      headers: headersList.map((e) => HarHeader.fromJson(e)).toList(),
      content: HarContent.fromJson(json['content'] ?? {}),
      redirectURL: json['redirectURL'] ?? '',
      headersSize: json['headersSize'] ?? -1,
      bodySize: json['bodySize'] ?? -1,
    );
  }

  Map<String, dynamic> toJson() => {
        'status': status,
        'statusText': statusText,
        'httpVersion': httpVersion,
        'headers': headers.map((e) => e.toJson()).toList(),
        'content': content.toJson(),
        'redirectURL': redirectURL,
        'headersSize': headersSize,
        'bodySize': bodySize,
      };
}

class HarContent {
  int size;
  String mimeType;
  String text;

  HarContent({
    required this.size,
    required this.mimeType,
    required this.text,
  });

  factory HarContent.fromJson(Map<String, dynamic> json) {
    return HarContent(
      size: json['size'] ?? 0,
      mimeType: json['mimeType'] ?? '',
      text: json['text'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'size': size,
        'mimeType': mimeType,
        'text': text,
      };
}
